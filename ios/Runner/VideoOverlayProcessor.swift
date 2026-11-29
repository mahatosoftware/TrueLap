import AVFoundation
import CoreGraphics
import CoreImage
import Foundation
import UIKit

/// Hardware-accelerated MP4 video processor for iOS using AVFoundation + CoreGraphics.
/// Burns per-frame PTS-synchronized timestamp overlays directly into the saved video
/// while preserving resolution, aspect ratio, orientation, and audio track.
final class VideoOverlayProcessor {

  struct Params {
    let inputPath: String
    let outputPath: String
    let burnTimestamp: Bool
    let burnFinishLine: Bool
    let finishLineX: CGFloat
    let position: String
    let formatPreset: String
    let fontSize: CGFloat
    let textColorArgb: Int
    let backgroundOpacity: CGFloat
    let tournamentName: String
    let matchId: String
    let cameraLabel: String
    let recordingStartEpochMillis: Int64
    let utcOffsetMillis: Int
    let matchElapsedAtStartMillis: Int64
  }

  static func process(params: Params) -> [String: Any] {
    let inputURL = URL(fileURLWithPath: params.inputPath)
    let outputURL = URL(fileURLWithPath: params.outputPath)
    if !FileManager.default.fileExists(atPath: params.inputPath) {
      return [
        "burned": false,
        "outputPath": params.inputPath,
        "errorMessage": "Input video file not found",
      ]
    }
    try? FileManager.default.removeItem(at: outputURL)

    let asset = AVURLAsset(url: inputURL)
    guard let videoTrack = asset.tracks(withMediaType: .video).first else {
      return [
        "burned": false,
        "outputPath": params.inputPath,
        "errorMessage": "No video track found",
      ]
    }

    let naturalSize = videoTrack.naturalSize
    let preferredTransform = videoTrack.preferredTransform
    let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
    let outSize = CGSize(width: abs(transformedRect.width), height: abs(transformedRect.height))
    let nominalFps = Double(max(videoTrack.nominalFrameRate, 1.0))
    let estimatedBitrate = Int(max(videoTrack.estimatedDataRate, Float(outSize.width * outSize.height * 4)))

    do {
      let reader = try AVAssetReader(asset: asset)
      let videoReaderSettings: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
      ]
      let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: videoReaderSettings)
      videoOutput.alwaysCopiesSampleData = false
      reader.add(videoOutput)

      let audioTrack = asset.tracks(withMediaType: .audio).first
      var audioOutput: AVAssetReaderTrackOutput?
      if let aTrack = audioTrack {
        let aOut = AVAssetReaderTrackOutput(track: aTrack, outputSettings: nil)
        reader.add(aOut)
        audioOutput = aOut
      }

      let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
      let videoCompression: [String: Any] = [
        AVVideoAverageBitRateKey: estimatedBitrate
      ]
      let videoWriterSettings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: Int(outSize.width),
        AVVideoHeightKey: Int(outSize.height),
        AVVideoCompressionPropertiesKey: videoCompression,
      ]
      let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoWriterSettings)
      videoInput.expectsMediaDataInRealTime = false
      writer.add(videoInput)

      let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: videoInput,
        sourcePixelBufferAttributes: [
          kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
          kCVPixelBufferWidthKey as String: Int(outSize.width),
          kCVPixelBufferHeightKey as String: Int(outSize.height),
        ]
      )

      var audioInput: AVAssetWriterInput?
      if audioTrack != nil {
        let aIn = AVAssetWriterInput(mediaType: .audio, outputSettings: nil)
        aIn.expectsMediaDataInRealTime = false
        writer.add(aIn)
        audioInput = aIn
      }

      guard reader.startReading() else {
        return [
          "burned": false,
          "outputPath": params.inputPath,
          "errorMessage": reader.error?.localizedDescription ?? "Failed to start AVAssetReader",
        ]
      }
      guard writer.startWriting() else {
        return [
          "burned": false,
          "outputPath": params.inputPath,
          "errorMessage": writer.error?.localizedDescription ?? "Failed to start AVAssetWriter",
        ]
      }
      writer.startSession(atSourceTime: .zero)

      let ciContext = CIContext()
      let dateFormatter = DateFormatter()
      dateFormatter.locale = Locale(identifier: "en_US_POSIX")
      dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
      dateFormatter.timeZone = TimeZone(secondsFromGMT: params.utcOffsetMillis / 1000)

      var frameCount = 0
      var droppedFrames = 0
      var firstPtsMs: Int64?
      var lastPtsMs: Int64 = 0
      let expectedIntervalMs = 1000.0 / nominalFps

      while reader.status == .reading {
        if let sampleBuffer = videoOutput.copyNextSampleBuffer() {
          while !videoInput.isReadyForMoreMediaData {
            Thread.sleep(forTimeInterval: 0.002)
          }
          let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
          let ptsMs = Int64((CMTimeGetSeconds(pts) * 1000.0).rounded())
          if firstPtsMs == nil { firstPtsMs = ptsMs }
          let relPtsMs = max(0, ptsMs - (firstPtsMs ?? ptsMs))

          if frameCount > 0 {
            let delta = Double(relPtsMs - lastPtsMs)
            if delta > expectedIntervalMs * 1.65 {
              droppedFrames += max(0, Int((delta / expectedIntervalMs).rounded()) - 1)
            }
          }
          lastPtsMs = relPtsMs
          frameCount += 1

          if let srcBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
             let pool = adaptor.pixelBufferPool {
            var dstBuffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &dstBuffer)
            if let dst = dstBuffer {
              var ciImage = CIImage(cvPixelBuffer: srcBuffer)
              if !preferredTransform.isIdentity {
                ciImage = ciImage.transformed(by: preferredTransform)
                let extent = ciImage.extent
                ciImage = ciImage.transformed(
                  by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y)
                )
              }

              if let overlayCG = renderOverlayImage(
                size: outSize,
                ptsMillis: relPtsMs,
                frameNumber: frameCount,
                params: params,
                dateFormatter: dateFormatter
              ) {
                let overlayCI = CIImage(cgImage: overlayCG)
                ciImage = overlayCI.composited(over: ciImage)
              }

              ciContext.render(ciImage, to: dst)
              adaptor.append(dst, withPresentationTime: pts)
            }
          }
        } else {
          break
        }
      }

      if let aOut = audioOutput, let aIn = audioInput {
        while let audioSample = aOut.copyNextSampleBuffer() {
          while !aIn.isReadyForMoreMediaData {
            Thread.sleep(forTimeInterval: 0.002)
          }
          aIn.append(audioSample)
        }
        aIn.markAsFinished()
      }

      videoInput.markAsFinished()
      let sema = DispatchSemaphore(value: 0)
      writer.finishWriting {
        sema.signal()
      }
      sema.wait()

      if writer.status == .completed {
        let estimatedFps = lastPtsMs > 0 ? (Double(frameCount) * 1000.0 / Double(lastPtsMs)) : nominalFps
        return [
          "burned": true,
          "outputPath": params.outputPath,
          "frameCount": frameCount,
          "droppedFrames": droppedFrames,
          "estimatedFps": estimatedFps,
          "width": Int(outSize.width),
          "height": Int(outSize.height),
          "durationMillis": Int(lastPtsMs),
        ]
      } else {
        return [
          "burned": false,
          "outputPath": params.inputPath,
          "errorMessage": writer.error?.localizedDescription ?? "AVAssetWriter failed",
        ]
      }
    } catch {
      return [
        "burned": false,
        "outputPath": params.inputPath,
        "errorMessage": error.localizedDescription,
      ]
    }
  }

  private static func renderOverlayImage(
    size: CGSize,
    ptsMillis: Int64,
    frameNumber: Int,
    params: Params,
    dateFormatter: DateFormatter
  ) -> CGImage? {
    let scale = max(1.0, size.width / 720.0)
    let fontSize = params.fontSize * scale
    let font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .bold)

    let a = CGFloat((params.textColorArgb >> 24) & 0xFF) / 255.0
    let r = CGFloat((params.textColorArgb >> 16) & 0xFF) / 255.0
    let g = CGFloat((params.textColorArgb >> 8) & 0xFF) / 255.0
    let b = CGFloat(params.textColorArgb & 0xFF) / 255.0
    let textColor = UIColor(red: r, green: g, blue: b, alpha: a)

    let lines = buildLines(ptsMillis: ptsMillis, frameNumber: frameNumber, params: params, dateFormatter: dateFormatter)
    let attrs: [NSAttributedString.Key: Any] = [
      .font: font,
      .foregroundColor: textColor,
    ]

    let padX = fontSize * 0.65
    let padY = fontSize * 0.45
    let lineHeight = fontSize * 1.25

    var maxWidth: CGFloat = 0
    for line in lines {
      let w = (line as NSString).size(withAttributes: attrs).width
      if w > maxWidth { maxWidth = w }
    }

    let boxW = min(maxWidth + padX * 2, size.width * 0.92)
    let boxH = CGFloat(lines.count) * lineHeight + padY * 2
    let margin = max(14.0, size.width * 0.02)

    let x: CGFloat = (params.position == "topRight" || params.position == "bottomRight")
      ? max(margin, size.width - boxW - margin)
      : margin
    let y: CGFloat = (params.position == "bottomLeft" || params.position == "bottomRight")
      ? max(margin, size.height - boxH - margin)
      : margin

    let renderer = UIGraphicsImageRenderer(size: size)
    let uiImage = renderer.image { ctx in
      // 1. Draw vertical finish-line hairline if enabled
      if params.burnFinishLine {
        let lineX = min(max(size.width * params.finishLineX, 0), size.width)
        let lineWidth = max(2.5, size.width / 480.0)
        UIColor(red: 239/255.0, green: 68/255.0, blue: 68/255.0, alpha: 0.9).setStroke()
        let linePath = UIBezierPath()
        linePath.lineWidth = lineWidth
        linePath.move(to: CGPoint(x: lineX, y: 0))
        linePath.addLine(to: CGPoint(x: lineX, y: size.height))
        linePath.stroke()

        let tagFont = UIFont.monospacedSystemFont(ofSize: max(10.0, size.width / 80.0), weight: .bold)
        let tagAttrs: [NSAttributedString.Key: Any] = [.font: tagFont, .foregroundColor: UIColor.white]
        let tagText = "FINISH" as NSString
        let tagSize = tagText.size(withAttributes: tagAttrs)
        let pad = tagFont.pointSize * 0.45
        let tagW = tagSize.width + pad * 2
        let tagH = tagSize.height + pad * 1.4
        let tagX = min(max(lineX - tagW / 2.0, 4.0), size.width - tagW - 4.0)
        let tagY = size.height - tagH - 6.0
        let tagRect = CGRect(x: tagX, y: tagY, width: tagW, height: tagH)
        UIColor(red: 239/255.0, green: 68/255.0, blue: 68/255.0, alpha: 0.86).setFill()
        UIBezierPath(roundedRect: tagRect, cornerRadius: 4.0).fill()
        tagText.draw(at: CGPoint(x: tagX + pad, y: tagY + pad * 0.7), withAttributes: tagAttrs)
      }

      // 1b. Draw subtle TrueLap broadcast watermark in opposite corner
      let wmFont = UIFont.monospacedSystemFont(ofSize: max(12.0, size.width / 56.0), weight: .bold)
      let wmAttrs: [NSAttributedString.Key: Any] = [
        .font: wmFont,
        .foregroundColor: UIColor(red: 56/255.0, green: 189/255.0, blue: 248/255.0, alpha: 0.92),
      ]
      let wmText = "TrueLap" as NSString
      let wmSize = wmText.size(withAttributes: wmAttrs)
      let wmPadX = wmFont.pointSize * 0.55
      let wmPadY = wmFont.pointSize * 0.35
      let wmW = wmSize.width + wmPadX * 2
      let wmH = wmSize.height + wmPadY * 2
      let wmX = max(margin, size.width - wmW - margin)
      let wmY = (params.burnTimestamp && params.position == "bottomRight")
        ? margin
        : max(margin, size.height - wmH - margin)
      let wmRect = CGRect(x: wmX, y: wmY, width: wmW, height: wmH)
      let wmPath = UIBezierPath(roundedRect: wmRect, cornerRadius: 8.0)
      UIColor(red: 10/255.0, green: 15/255.0, blue: 28/255.0, alpha: params.backgroundOpacity).setFill()
      wmPath.fill()
      UIColor(red: 56/255.0, green: 189/255.0, blue: 248/255.0, alpha: 0.55).setStroke()
      wmPath.lineWidth = max(1.5, size.width / 640.0)
      wmPath.stroke()
      wmText.draw(at: CGPoint(x: wmX + wmPadX, y: wmY + wmPadY), withAttributes: wmAttrs)

      if !params.burnTimestamp { return }

      // 2. Draw timestamp HUD box
      let rect = CGRect(x: x, y: y, width: boxW, height: boxH)
      let path = UIBezierPath(roundedRect: rect, cornerRadius: fontSize * 0.4)
      UIColor(red: 10/255.0, green: 15/255.0, blue: 28/255.0, alpha: params.backgroundOpacity).setFill()
      path.fill()
      UIColor(red: 56/255.0, green: 189/255.0, blue: 248/255.0, alpha: 0.55).setStroke()
      path.lineWidth = max(1.5, size.width / 640.0)
      path.stroke()

      var textY = y + padY
      for line in lines {
        (line as NSString).draw(at: CGPoint(x: x + padX, y: textY), withAttributes: attrs)
        textY += lineHeight
      }
    }
    return uiImage.cgImage
  }

  private static func buildLines(
    ptsMillis: Int64,
    frameNumber: Int,
    params: Params,
    dateFormatter: DateFormatter
  ) -> [String] {
    let wallDate = Date(timeIntervalSince1970: Double(params.recordingStartEpochMillis + ptsMillis) / 1000.0)
    let wallStr = dateFormatter.string(from: wallDate)
    let recStr = formatHmsMs(ptsMillis)
    let matchStr = formatHmsMs(params.matchElapsedAtStartMillis + ptsMillis)
    let frameStr = String(format: "F#%05d", frameNumber)

    switch params.formatPreset {
    case "compactElapsed":
      return [
        "TrueLap | \(params.cameraLabel) | \(params.matchId)",
        "REC \(recStr) | \(frameStr)",
      ]
    case "wallClockAndFrame":
      return [
        "TrueLap | \(params.cameraLabel)",
        "\(wallStr) | \(frameStr)",
      ]
    case "matchAndTournament":
      return [
        "TrueLap | \(params.tournamentName) | \(params.matchId)",
        "MATCH \(matchStr) | REC \(recStr) | \(frameStr)",
      ]
    default:
      return [
        "TrueLap | \(params.tournamentName) | \(params.matchId) | \(params.cameraLabel)",
        wallStr,
        "REC \(recStr) | MATCH \(matchStr) | \(frameStr)",
      ]
    }
  }

  private static func formatHmsMs(_ ms: Int64) -> String {
    let safe = max(0, ms)
    let h = safe / 3_600_000
    let m = (safe % 3_600_000) / 60_000
    let s = (safe % 60_000) / 1_000
    let rem = safe % 1_000
    return String(format: "%02d:%02d:%02d.%03d", h, m, s, rem)
  }
}

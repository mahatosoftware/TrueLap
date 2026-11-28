import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:truelap/core/models/domain_models.dart';

class CertificateGenerator {
  /// Generates an official Certificate of Merit or Participation as a PDF byte array
  static Future<Uint8List> generateAthleteCertificate({
    required Event event,
    required Race race,
    required RankedAthlete athlete,
    required String refereeName,
    required String refereeSignatureHash,
    double? windSpeedMps,
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return pw.Container(
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.blue900, width: 4),
              borderRadius: pw.BorderRadius.circular(16),
            ),
            padding: const pw.EdgeInsets.all(36),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                // Header
                pw.Column(
                  children: [
                    pw.Text(
                      'TRUELAP CERTIFIED OFFICIAL SPORTS RESULT',
                      style: pw.TextStyle(
                        color: PdfColors.blue900,
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                        letterSpacing: 2.0,
                      ),
                    ),
                    pw.SizedBox(height: 8),
                    pw.Text(
                      athlete.rank <= 3 ? 'CERTIFICATE OF MERIT' : 'CERTIFICATE OF PARTICIPATION',
                      style: pw.TextStyle(
                        fontSize: 32,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.black,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      event.name,
                      style: const pw.TextStyle(fontSize: 18, color: PdfColors.grey700),
                    ),
                  ],
                ),

                // Body Text
                pw.Column(
                  children: [
                    pw.Text('This is to officially certify that', style: const pw.TextStyle(fontSize: 16)),
                    pw.SizedBox(height: 12),
                    pw.Text(
                      athlete.participantName.toUpperCase(),
                      style: pw.TextStyle(
                        fontSize: 28,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.blue800,
                      ),
                    ),
                    pw.SizedBox(height: 8),
                    pw.Text(
                      'representing ${athlete.teamName} (Bib #${athlete.bibNumber})',
                      style: const pw.TextStyle(fontSize: 15, color: PdfColors.grey800),
                    ),
                    pw.SizedBox(height: 12),
                    pw.Text(
                      'has achieved Rank ${athlete.rank} in the ${race.category} ${race.discipline}',
                      style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      'Official Electronic Timing: ${athlete.formattedTime} seconds${windSpeedMps != null ? ' (Wind: ${windSpeedMps >= 0 ? '+' : ''}${windSpeedMps.toStringAsFixed(1)} m/s)' : ''}',
                      style: pw.TextStyle(
                        fontSize: 18,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.green800,
                      ),
                    ),
                  ],
                ),

                // Signatures & Verification Seal
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Chief Referee: $refereeName', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'Digital Verification Signature: ${refereeSignatureHash.substring(0, 16)}...',
                          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text('Platform: TrueLap Precision Sports OS', style: const pw.TextStyle(fontSize: 10)),
                        pw.Text('Every Race. Every Result. Fair.', style: pw.TextStyle(fontSize: 9, fontStyle: pw.FontStyle.italic)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );

    return pdf.save();
  }
}

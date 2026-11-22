import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/reports/certificate_generator.dart';

void main() {
  group('CertificateGenerator Unit Tests', () {
    test('Generates non-empty valid PDF byte array for athlete certificate', () async {
      final event = Event(
        id: 'evt_1',
        orgId: 'org_1',
        name: 'Annual School Sports Meet 2026',
        venue: 'Main Track Stadium',
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 2)),
      );

      const race = Race(
        id: 'race_1',
        eventId: 'evt_1',
        sportType: 'ATHLETICS',
        category: 'Boys U-16',
        discipline: '100m Sprint',
        distanceMeters: 100,
      );

      const athlete = RankedAthlete(
        rank: 1,
        laneNumber: 3,
        bibNumber: '104',
        participantName: 'Aryan Sharma',
        teamName: 'Green House',
        elapsedMillis: 11428,
        formattedTime: '11.428',
        points: 10,
      );

      final pdfBytes = await CertificateGenerator.generateAthleteCertificate(
        event: event,
        race: race,
        athlete: athlete,
        refereeName: 'Col. Rajesh Nair',
        refereeSignatureHash: 'a89cbf419082dafe01283948572018a',
      );

      expect(pdfBytes, isNotEmpty);
      // PDF documents start with %PDF header
      expect(pdfBytes.sublist(0, 4), equals([0x25, 0x50, 0x44, 0x46]));
    });
  });
}

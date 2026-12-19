import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/meet_workflow_models.dart';
import 'package:truelap/core/models/tournament_management_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/age_eligibility_service.dart';
import 'package:truelap/core/services/medal_tally_service.dart';
import 'package:truelap/core/services/participant_import_service.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';
import 'package:truelap/features/fixtures/qualification_engine.dart';

void main() {
  final refDate = DateTime(2026, 6, 1);

  Tournament makeTournament({
    List<Participant> participants = const [],
    List<TournamentEvent> events = const [],
    List<EventRegistration> registrations = const [],
    Map<String, OfficialResult> heatResults = const {},
    Map<String, ResultReviewRecord> reviewRecords = const {},
    MedalRankingMode medalRankingMode = MedalRankingMode.goldThenSilverThenBronze,
  }) {
    return Tournament(
      id: 'T1',
      orgId: 'ORG1',
      name: 'District Athletics 2026',
      venue: 'City Stadium',
      laneCount: 8,
      startDate: refDate,
      endDate: refDate.add(const Duration(days: 2)),
      ageReferenceDate: refDate,
      participants: participants,
      events: events,
      eventRegistrations: registrations,
      heatResults: heatResults,
      reviewRecords: reviewRecords,
      medalRankingMode: medalRankingMode,
    );
  }

  group('AgeEligibilityService', () {
    test('calculates exact completed years from DOB using reference date', () {
      expect(AgeEligibilityService.calculateAgeYears('2011-05-31', refDate), 15);
      expect(AgeEligibilityService.calculateAgeYears('2011-06-01', refDate), 15);
      expect(AgeEligibilityService.calculateAgeYears('2011-06-02', refDate), 14);
      expect(AgeEligibilityService.calculateAgeYears('01/06/2010', refDate), 16);
      expect(AgeEligibilityService.calculateAgeYears('invalid', refDate), isNull);
    });

    test('validates gender and max age for event eligibility', () {
      const event = TournamentEvent(
        id: 'ev_u16_b_100',
        tournamentId: 'T1',
        categoryId: 'u16_boys',
        categoryName: 'Boys Under 16',
        discipline: '100m Sprint',
        genderEligibility: 'Male',
        ageCategoryId: 'u16_boys',
      );
      const validBoy = Participant(
        id: 'p1',
        eventId: 'T1',
        athleteId: 'ATH01',
        name: 'Arjun',
        gender: 'Male',
        dob: '2011-04-10',
        teamName: 'Red House',
        bibNumber: '101',
      );
      const overAgeBoy = Participant(
        id: 'p2',
        eventId: 'T1',
        athleteId: 'ATH02',
        name: 'Vikram',
        gender: 'Male',
        dob: '2009-01-01',
        teamName: 'Red House',
        bibNumber: '102',
      );
      const wrongGender = Participant(
        id: 'p3',
        eventId: 'T1',
        athleteId: 'ATH03',
        name: 'Priya',
        gender: 'Female',
        dob: '2011-04-10',
        teamName: 'Blue House',
        bibNumber: '103',
      );

      final rules = AgeCategoryRule.defaultRules();
      expect(
        AgeEligibilityService.validateParticipantForEvent(
          participant: validBoy,
          event: event,
          ageReferenceDate: refDate,
          ageCategories: rules,
        ).isEligible,
        isTrue,
      );
      expect(
        AgeEligibilityService.validateParticipantForEvent(
          participant: overAgeBoy,
          event: event,
          ageReferenceDate: refDate,
          ageCategories: rules,
        ).isEligible,
        isFalse,
      );
      expect(
        AgeEligibilityService.validateParticipantForEvent(
          participant: wrongGender,
          event: event,
          ageReferenceDate: refDate,
          ageCategories: rules,
        ).isEligible,
        isFalse,
      );
    });

    test('detects hard duplicates by AthleteID and Bib, warns only on same name+DOB+team', () {
      const existing = [
        Participant(
          id: 'p1',
          eventId: 'T1',
          athleteId: 'ATH001',
          name: 'Rahul Verma',
          gender: 'Male',
          dob: '2011-05-05',
          teamName: 'Springfield High',
          bibNumber: '101',
        ),
      ];

      final dupId = AgeEligibilityService.checkDuplicateParticipant(
        candidate: const Participant(
          id: 'p2',
          eventId: 'T1',
          athleteId: 'ATH001',
          name: 'Other Person',
          gender: 'Male',
          dob: '2011-05-05',
          teamName: 'Other School',
          bibNumber: '102',
        ),
        existing: existing,
      );
      expect(dupId.isHardDuplicate, isTrue);

      final dupBib = AgeEligibilityService.checkDuplicateParticipant(
        candidate: const Participant(
          id: 'p3',
          eventId: 'T1',
          athleteId: 'ATH009',
          name: 'Other Person',
          gender: 'Male',
          dob: '2011-05-05',
          teamName: 'Other School',
          bibNumber: '101',
        ),
        existing: existing,
      );
      expect(dupBib.isHardDuplicate, isTrue);

      final possibleDup = AgeEligibilityService.checkDuplicateParticipant(
        candidate: const Participant(
          id: 'p4',
          eventId: 'T1',
          athleteId: 'ATH002',
          name: 'Rahul Verma',
          gender: 'Male',
          dob: '2011-05-05',
          teamName: 'Springfield High',
          bibNumber: '202',
        ),
        existing: existing,
      );
      expect(possibleDup.isHardDuplicate, isFalse);
      expect(possibleDup.warnings, isNotEmpty);
    });
  });

  group('ParticipantImportService', () {
    test('validates rows, counts valid/warning/rejected, and builds error report', () {
      const event = TournamentEvent(
        id: 'ev1',
        tournamentId: 'T1',
        categoryId: 'u16_boys',
        categoryName: 'Boys Under 16',
        discipline: '100m Sprint',
        genderEligibility: 'Male',
        ageCategoryId: 'u16_boys',
      );
      final t = makeTournament(events: [event]);
      const csv = 'AthleteID,FullName,DOB,Gender,Team,Bib,Category,SeedTime,Events\n'
          'ATH001,Arjun Sharma,2011-04-12,Male,Springfield High,101,Boys Under 16,11.45,100m Sprint\n'
          'ATH002,,2011-04-12,Male,Springfield High,102,Boys Under 16,11.80,100m Sprint\n'
          'ATH003,Rohan Das,2011-04-12,Male,Riverdale High,,Boys Under 16,12.00,Unknown Event\n'
          'ATH001,Duplicate ID,2011-04-12,Male,Riverdale High,104,Boys Under 16,12.10,100m Sprint\n';

      final preview = ParticipantImportService.buildParticipantPreview(
        rawInput: csv,
        tournament: t,
        organizationId: 'ORG1',
        includeEventNominations: true,
      );

      expect(preview.totalRows, 4);
      expect(preview.validCount, 1);
      expect(preview.warningCount, 1);
      expect(preview.rejectedCount, 2);
      expect(preview.rows.first.matchedEventIds, ['ev1']);
      expect(preview.buildErrorReportCsv(), contains('Duplicate Athlete ID'));
    });

    test('bulk nomination matches strictly by AthleteID/Bib and rejects duplicates', () {
      const p1 = Participant(
        id: 'p1',
        eventId: 'T1',
        athleteId: 'ATH001',
        name: 'Arjun',
        gender: 'Male',
        dob: '2011-04-12',
        teamName: 'Red',
        bibNumber: '101',
      );
      const ev = TournamentEvent(
        id: 'ev1',
        tournamentId: 'T1',
        categoryId: 'u16_boys',
        categoryName: 'Boys Under 16',
        discipline: '100m Sprint',
        genderEligibility: 'Male',
      );
      final t = makeTournament(participants: [p1], events: [ev]);
      const csv = 'AthleteID,Bib,EventName\n'
          'ATH001,101,100m Sprint\n'
          'ATH001,101,100m Sprint\n'
          'ATH999,999,100m Sprint\n';

      final preview = ParticipantImportService.buildBulkNominationPreview(
        rawInput: csv,
        tournament: t,
      );

      expect(preview.validCount, 1);
      expect(preview.rejectedCount, 2);
    });
  });

  group('HeatGenerator & Field Progression', () {
    test('generates 3 balanced preliminary heats for 22 athletes on 8 lanes', () {
      final plan = HeatGenerator.planHeats(participantCount: 22, laneCount: 8);
      expect(plan.requiresHeats, isTrue);
      expect(plan.heatsCount, 3);
      expect(plan.initialRoundType, RoundType.preliminary);

      final athletes = List.generate(
        22,
        (i) => Participant(
          id: 'p$i',
          eventId: 'T1',
          name: 'Athlete $i',
          gender: 'Male',
          dob: '2011-01-01',
          teamName: 'Team ${i % 4}',
          bibNumber: '${100 + i}',
          seedTimeSeconds: 11.0 + i * 0.1,
        ),
      );
      final heats = HeatGenerator.generateHeats(
        raceId: 'ev_100m',
        participants: athletes,
        laneCount: 8,
        mode: SeedingMode.serpentine,
      );
      expect(heats.length, 3);
      final sizes = heats.map((h) => h.lanes.length).toList()..sort();
      expect(sizes, [7, 7, 8]);
    });

    test('qualifies highest marks (descending) for field events', () {
      const h1 = Heat(id: 'lj_h1', raceId: 'lj', heatNumber: 1, lanes: []);
      final res = OfficialResult(
        id: 'res_lj_h1',
        raceId: 'lj',
        heatId: 'lj_h1',
        version: 1,
        refereeUserId: 'j1',
        refereeSignature: 'Judge',
        signedAt: refDate,
        isPublished: true,
        rankings: const [
          RankedAthlete(
            rank: 1,
            laneNumber: 1,
            bibNumber: '101',
            participantName: 'Short Jumper',
            teamName: 'A',
            elapsedMillis: 4500, // 4.50m
            formattedTime: '4.50m',
          ),
          RankedAthlete(
            rank: 2,
            laneNumber: 2,
            bibNumber: '102',
            participantName: 'Best Jumper',
            teamName: 'B',
            elapsedMillis: 6200, // 6.20m
            formattedTime: '6.20m',
          ),
          RankedAthlete(
            rank: 3,
            laneNumber: 3,
            bibNumber: '103',
            participantName: 'Mid Jumper',
            teamName: 'C',
            elapsedMillis: 5400, // 5.40m
            formattedTime: '5.40m',
          ),
        ],
      );

      final outcome = QualificationEngine.evaluateQualification(
        heatsInRound: const [h1],
        completedResults: [res],
        rule: const QualificationRule(
          type: QualificationType.topNPerHeat,
          qualifiersPerHeat: 2,
        ),
        isFieldEvent: true,
        requirePublishedResults: true,
      );

      expect(outcome.isReady, isTrue);
      expect(outcome.directQualifiers.map((q) => q.athlete.bibNumber).toList(), ['102', '103']);
    });
  });

  group('MedalTallyService & Result Revisions', () {
    test('awards medals strictly from approved finals, never from prelims or unapproved heats', () {
      const prelimHeat = Heat(id: 'h_pre', raceId: 'ev1', heatNumber: 1, lanes: []);
      const finalHeat = Heat(id: 'h_fin', raceId: 'ev1', heatNumber: 1, lanes: []);
      const ev = TournamentEvent(
        id: 'ev1',
        tournamentId: 'T1',
        categoryId: 'u16_boys',
        categoryName: 'Boys Under 16',
        discipline: '100m Sprint',
        genderEligibility: 'Male',
        rounds: [
          TournamentRound(
            id: 'r1',
            eventId: 'ev1',
            roundType: RoundType.preliminary,
            roundNumber: 1,
            heats: [prelimHeat],
          ),
          TournamentRound(
            id: 'r2',
            eventId: 'ev1',
            roundType: RoundType.finalRound,
            roundNumber: 2,
            heats: [finalHeat],
          ),
        ],
      );

      final prelimRes = OfficialResult(
        id: 'res_pre',
        raceId: 'ev1',
        heatId: 'h_pre',
        version: 1,
        refereeUserId: 'j1',
        refereeSignature: 'Judge',
        signedAt: refDate,
        isPublished: true,
        rankings: const [
          RankedAthlete(
            rank: 1,
            laneNumber: 4,
            bibNumber: '999',
            participantName: 'Prelim Only',
            teamName: 'Ghost Team',
            elapsedMillis: 11000,
            formattedTime: '11.00s',
          ),
        ],
      );

      final finalRes = OfficialResult(
        id: 'res_fin',
        raceId: 'ev1',
        heatId: 'h_fin',
        version: 1,
        refereeUserId: 'j1',
        refereeSignature: 'Judge',
        signedAt: refDate,
        isPublished: false,
        rankings: const [
          RankedAthlete(
            rank: 1,
            laneNumber: 4,
            bibNumber: '101',
            participantName: 'Gold Winner',
            teamName: 'Alpha',
            elapsedMillis: 11100,
            formattedTime: '11.10s',
          ),
          RankedAthlete(
            rank: 2,
            laneNumber: 5,
            bibNumber: '102',
            participantName: 'Silver Winner',
            teamName: 'Beta',
            elapsedMillis: 11300,
            formattedTime: '11.30s',
          ),
        ],
      );

      // Unapproved final should yield zero medals
      final unapprovedT = makeTournament(
        events: [ev],
        heatResults: {'h_pre': prelimRes, 'h_fin': finalRes},
        reviewRecords: {
          'h_pre': const ResultReviewRecord(
            heatId: 'h_pre',
            eventId: 'ev1',
            status: MeetRaceStatus.approved,
          ),
          'h_fin': const ResultReviewRecord(
            heatId: 'h_fin',
            eventId: 'ev1',
            status: MeetRaceStatus.awaitingReview,
          ),
        },
      );
      expect(MedalTallyService.computeAwards(unapprovedT), isEmpty);

      // Approved final awards medals ONLY from finalHeat, ignoring prelimHeat
      final approvedT = unapprovedT.copyWith(
        reviewRecords: {
          'h_pre': const ResultReviewRecord(
            heatId: 'h_pre',
            eventId: 'ev1',
            status: MeetRaceStatus.approved,
          ),
          'h_fin': const ResultReviewRecord(
            heatId: 'h_fin',
            eventId: 'ev1',
            status: MeetRaceStatus.approved,
          ),
        },
      );
      final report = MedalTallyService.buildReport(approvedT);
      expect(report.awards.length, 2);
      expect(report.teamStandings.map((s) => s.teamName).toList(), ['Alpha', 'Beta']);
      expect(report.byGender['Male']?.first.teamName, 'Alpha');
      expect(report.byCategory['Boys Under 16']?.first.gold, 1);
    });

    test('preserves immutable ResultRevision and tally history on formal amendment', () async {
      final controller = TournamentRaceControlController();
      const finalHeat = Heat(id: 'h_fin', raceId: 'ev1', heatNumber: 1, lanes: []);
      const ev = TournamentEvent(
        id: 'ev1',
        tournamentId: 'T1',
        categoryId: 'u16_boys',
        categoryName: 'Boys Under 16',
        discipline: '100m Sprint',
        genderEligibility: 'Male',
        rounds: [
          TournamentRound(
            id: 'r1',
            eventId: 'ev1',
            roundType: RoundType.finalRound,
            roundNumber: 1,
            heats: [finalHeat],
          ),
        ],
      );
      final originalRes = OfficialResult(
        id: 'res_fin',
        raceId: 'ev1',
        heatId: 'h_fin',
        version: 1,
        refereeUserId: 'j1',
        refereeSignature: 'Judge',
        signedAt: refDate,
        isPublished: true,
        rankings: const [
          RankedAthlete(
            rank: 1,
            laneNumber: 4,
            bibNumber: '101',
            participantName: 'Alpha Runner',
            teamName: 'Alpha',
            elapsedMillis: 11100,
            formattedTime: '11.10s',
          ),
        ],
      );
      await controller.upsertTournament(makeTournament(
        events: [ev],
        heatResults: {'h_fin': originalRes},
        reviewRecords: {
          'h_fin': const ResultReviewRecord(
            heatId: 'h_fin',
            eventId: 'ev1',
            status: MeetRaceStatus.approved,
          ),
        },
      ));

      final amended = originalRes.copyWith(
        rankings: const [
          RankedAthlete(
            rank: 1,
            laneNumber: 5,
            bibNumber: '102',
            participantName: 'Beta Runner',
            teamName: 'Beta',
            elapsedMillis: 11050,
            formattedTime: '11.05s',
          ),
        ],
      );

      final res = await controller.amendApprovedResultAndRecalculate(
        tournamentId: 'T1',
        eventId: 'ev1',
        roundId: 'r1',
        heatId: 'h_fin',
        amendedResult: amended,
        reason: 'Photo-finish correction confirmed',
        reviewerId: 'cj1',
        reviewerName: 'Chief Judge',
      );

      expect(res.updatedTournament.resultRevisions.length, 1);
      expect(res.updatedTournament.resultRevisions.first.version, 1);
      expect(res.updatedTournament.heatResults['h_fin']?.version, 2);
      expect(res.updatedTournament.medalTallyHistory.length, 1);
      expect(res.updatedTournament.medalTallyHistory.first.previousSummary, contains('Alpha'));
      expect(res.updatedTournament.medalTallyHistory.first.updatedSummary, contains('Beta'));
    });
  });
}

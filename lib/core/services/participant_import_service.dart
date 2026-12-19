import 'package:csv/csv.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_management_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/age_eligibility_service.dart';

enum ImportRowStatus { valid, warning, rejected }

class ImportColumnMapping {
  final int? athleteIdIndex;
  final int? fullNameIndex;
  final int? dobIndex;
  final int? genderIndex;
  final int? teamIndex;
  final int? bibIndex;
  final int? contactPhoneIndex;
  final int? contactEmailIndex;
  final int? seedTimeIndex;
  final int? categoryIndex;
  final int? eventsIndex; // optional semicolon/pipe separated event names

  const ImportColumnMapping({
    this.athleteIdIndex,
    this.fullNameIndex,
    this.dobIndex,
    this.genderIndex,
    this.teamIndex,
    this.bibIndex,
    this.contactPhoneIndex,
    this.contactEmailIndex,
    this.seedTimeIndex,
    this.categoryIndex,
    this.eventsIndex,
  });

  /// Auto-detects column indices from a CSV/Excel header row.
  factory ImportColumnMapping.autoDetect(List<String> headers) {
    int? find(List<String> aliases) {
      for (int i = 0; i < headers.length; i++) {
        final h = headers[i].trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        if (aliases.contains(h)) return i;
      }
      return null;
    }

    return ImportColumnMapping(
      athleteIdIndex: find(['athleteid', 'participantid', 'id', 'regno', 'registrationid']),
      fullNameIndex: find(['fullname', 'name', 'athletename', 'participantname', 'studentname']),
      dobIndex: find(['dob', 'dateofbirth', 'birthdate', 'birthday']),
      genderIndex: find(['gender', 'sex']),
      teamIndex: find(['team', 'school', 'club', 'institution', 'house', 'teamname', 'schoolname']),
      bibIndex: find(['bib', 'bibnumber', 'bibno', 'chestnumber', 'chestno']),
      contactPhoneIndex: find(['phone', 'mobile', 'contactphone', 'contact']),
      contactEmailIndex: find(['email', 'contactemail']),
      seedTimeIndex: find(['seedtime', 'seed', 'seedmark', 'besttime', 'pb']),
      categoryIndex: find(['category', 'agecategory', 'group', 'division']),
      eventsIndex: find(['event', 'events', 'eventname', 'nomination', 'nominations', 'race', 'races']),
    );
  }
}

class ParsedImportRow {
  final int rowNumber; // 1-based data row number (header excluded)
  final ImportRowStatus status;
  final Participant? participant;
  final int? calculatedAge;
  final List<String> matchedEventIds;
  final List<String> unmatchedEventNames;
  final List<String> errors;
  final List<String> warnings;

  const ParsedImportRow({
    required this.rowNumber,
    required this.status,
    this.participant,
    this.calculatedAge,
    this.matchedEventIds = const [],
    this.unmatchedEventNames = const [],
    this.errors = const [],
    this.warnings = const [],
  });
}

class ParticipantImportPreview {
  final List<String> headers;
  final ImportColumnMapping mapping;
  final List<ParsedImportRow> rows;
  final bool includeEventNominations;

  const ParticipantImportPreview({
    required this.headers,
    required this.mapping,
    required this.rows,
    this.includeEventNominations = false,
  });

  int get totalRows => rows.length;
  int get validCount => rows.where((r) => r.status == ImportRowStatus.valid).length;
  int get warningCount => rows.where((r) => r.status == ImportRowStatus.warning).length;
  int get rejectedCount => rows.where((r) => r.status == ImportRowStatus.rejected).length;
  int get readyToImportCount => validCount + warningCount;

  List<ParsedImportRow> get importableRows =>
      rows.where((r) => r.status != ImportRowStatus.rejected && r.participant != null).toList();

  List<ParsedImportRow> get rejectedRows =>
      rows.where((r) => r.status == ImportRowStatus.rejected).toList();

  /// Generates a CSV error report summarizing all rejected and warning rows.
  String buildErrorReportCsv() {
    final buffer = StringBuffer();
    buffer.writeln('Row,Status,AthleteID,Name,Bib,Issues');
    for (final row in rows) {
      if (row.status == ImportRowStatus.valid) continue;
      final issues = [...row.errors, ...row.warnings].join(' | ').replaceAll('"', '""');
      final p = row.participant;
      buffer.writeln(
        '${row.rowNumber},${row.status.name},"${p?.athleteId ?? ''}","${p?.name ?? ''}","${p?.bibNumber ?? ''}","$issues"',
      );
    }
    return buffer.toString();
  }
}

class NominationMatchRow {
  final int rowNumber;
  final ImportRowStatus status;
  final String athleteIdentifier;
  final String eventName;
  final Participant? matchedParticipant;
  final TournamentEvent? matchedEvent;
  final List<String> errors;
  final List<String> warnings;

  const NominationMatchRow({
    required this.rowNumber,
    required this.status,
    required this.athleteIdentifier,
    required this.eventName,
    this.matchedParticipant,
    this.matchedEvent,
    this.errors = const [],
    this.warnings = const [],
  });
}

class BulkNominationPreview {
  final List<NominationMatchRow> rows;

  const BulkNominationPreview({required this.rows});

  int get totalRows => rows.length;
  int get validCount => rows.where((r) => r.status == ImportRowStatus.valid).length;
  int get warningCount => rows.where((r) => r.status == ImportRowStatus.warning).length;
  int get rejectedCount => rows.where((r) => r.status == ImportRowStatus.rejected).length;
  List<NominationMatchRow> get importableRows => rows
      .where((r) =>
          r.status != ImportRowStatus.rejected &&
          r.matchedParticipant != null &&
          r.matchedEvent != null)
      .toList();
}

/// Validates and previews CSV / tabular participant imports and event nomination files.
class ParticipantImportService {
  const ParticipantImportService._();

  static const String participantsTemplateCsv =
      'AthleteID,FullName,DOB,Gender,Team,Bib,Category,SeedTime,Phone,Email\n'
      'ATH001,Arjun Sharma,2011-04-12,Male,Springfield High,101,Boys Under 16,11.45,9876543210,arjun@example.com\n'
      'ATH002,Priya Sen,2011-08-22,Female,Riverdale School,201,Girls Under 16,12.30,9876543211,priya@example.com\n';

  static const String participantsWithEventsTemplateCsv =
      'AthleteID,FullName,DOB,Gender,Team,Bib,Category,SeedTime,Events\n'
      'ATH001,Arjun Sharma,2011-04-12,Male,Springfield High,101,Boys Under 16,11.45,100m Sprint;200m Sprint\n'
      'ATH002,Priya Sen,2011-08-22,Female,Riverdale School,201,Girls Under 16,12.30,100m Sprint\n';

  static const String eventNominationsTemplateCsv =
      'AthleteID,Bib,EventName\n'
      'ATH001,101,100m Sprint\n'
      'ATH001,101,200m Sprint\n'
      'ATH002,201,100m Sprint\n';

  /// Parses raw CSV (or TSV if tabs are detected) into rows.
  static List<List<String>> parseTable(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return const [];
    final firstLine = trimmed.split('\n').first;
    final delimiter = firstLine.contains('\t') ? '\t' : ',';
    final converter = CsvDecoder(fieldDelimiter: delimiter);
    final decoded = converter.convert(trimmed);
    return decoded
        .map((row) => row.map((cell) => cell.toString().trim()).toList())
        .where((row) => row.any((c) => c.isNotEmpty))
        .toList();
  }

  /// Validates every row against tournament rules, duplicate checks, and optional events.
  /// Never silently skips invalid rows.
  static ParticipantImportPreview buildParticipantPreview({
    required String rawInput,
    required Tournament tournament,
    required String organizationId,
    ImportColumnMapping? customMapping,
    bool includeEventNominations = false,
    NominationSource source = NominationSource.csvImport,
  }) {
    final table = parseTable(rawInput);
    if (table.isEmpty) {
      return ParticipantImportPreview(
        headers: const [],
        mapping: const ImportColumnMapping(),
        rows: const [],
        includeEventNominations: includeEventNominations,
      );
    }

    final headers = table.first;
    final mapping = customMapping ?? ImportColumnMapping.autoDetect(headers);
    final dataRows = table.sublist(1);
    final existingSoFar = List<Participant>.from(tournament.participants);
    final parsedRows = <ParsedImportRow>[];

    String cell(List<String> row, int? idx) {
      if (idx == null || idx < 0 || idx >= row.length) return '';
      return row[idx].trim();
    }

    for (int i = 0; i < dataRows.length; i++) {
      final raw = dataRows[i];
      final rowNumber = i + 1;
      final errors = <String>[];
      final warnings = <String>[];

      final rawAthleteId = cell(raw, mapping.athleteIdIndex);
      final name = cell(raw, mapping.fullNameIndex);
      final dob = cell(raw, mapping.dobIndex);
      final rawGender = cell(raw, mapping.genderIndex);
      final team = cell(raw, mapping.teamIndex);
      final bib = cell(raw, mapping.bibIndex);
      final phone = cell(raw, mapping.contactPhoneIndex);
      final email = cell(raw, mapping.contactEmailIndex);
      final rawSeed = cell(raw, mapping.seedTimeIndex);
      final category = cell(raw, mapping.categoryIndex);
      final rawEvents = cell(raw, mapping.eventsIndex);

      // Required field checks
      if (name.isEmpty) errors.add('Missing required Full Name.');
      if (team.isEmpty) errors.add('Missing required Team / Institution.');
      if (bib.isEmpty) warnings.add('Bib number is blank; assign before race lock.');

      // Gender validation
      final normalizedGender = AgeEligibilityService.normalizeGender(rawGender);
      if (rawGender.isEmpty) {
        errors.add('Missing required Gender.');
      } else if (normalizedGender.isEmpty) {
        errors.add('Invalid Gender "$rawGender" (use Male, Female, or Other).');
      }

      // DOB validation & age calculation
      final age = AgeEligibilityService.calculateAgeYears(
        dob,
        tournament.effectiveAgeReferenceDate,
      );
      if (dob.isEmpty) {
        errors.add('Missing required Date of Birth (YYYY-MM-DD).');
      } else if (age == null) {
        errors.add('Invalid Date of Birth "$dob" (use YYYY-MM-DD or DD/MM/YYYY).');
      }

      // Seed time parsing
      double? seedTime;
      if (rawSeed.isNotEmpty) {
        seedTime = double.tryParse(rawSeed);
        if (seedTime == null || seedTime < 0) {
          warnings.add('Invalid Seed Time "$rawSeed" ignored.');
          seedTime = null;
        }
      }

      // Email format sanity check
      if (email.isNotEmpty && !email.contains('@')) {
        warnings.add('Contact email "$email" may be invalid.');
      }

      final effectiveAthleteId =
          rawAthleteId.isNotEmpty ? rawAthleteId : 'ATH_${tournament.id}_$rowNumber';
      final participant = Participant(
        id: 'p_${tournament.id}_${effectiveAthleteId.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_')}',
        eventId: tournament.id,
        organizationId: organizationId,
        athleteId: rawAthleteId.isNotEmpty ? rawAthleteId : effectiveAthleteId,
        name: name,
        gender: normalizedGender.isNotEmpty ? normalizedGender : rawGender,
        dob: dob,
        teamName: team,
        bibNumber: bib,
        category: category.isNotEmpty ? category : null,
        seedTimeSeconds: seedTime,
        contactPhone: phone.isNotEmpty ? phone : null,
        contactEmail: email.isNotEmpty ? email : null,
        nominationSource: source.name,
        registrationStatus: RegistrationStatus.active.name,
      );

      // Duplicate check (strictly by AthleteID/Bib, warning only for name+DOB+team)
      final dupCheck = AgeEligibilityService.checkDuplicateParticipant(
        candidate: participant,
        existing: existingSoFar,
      );
      if (dupCheck.isHardDuplicate && dupCheck.hardReason != null) {
        errors.add(dupCheck.hardReason!);
      }
      warnings.addAll(dupCheck.warnings);

      // Event nomination mapping (optional)
      final matchedEventIds = <String>[];
      final unmatchedEvents = <String>[];
      if (includeEventNominations && rawEvents.isNotEmpty) {
        final tokens = rawEvents
            .split(RegExp(r'[;|]'))
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty);
        for (final token in tokens) {
          final normToken = token.toLowerCase();
          final matched = tournament.events.where((ev) {
            final full = '${ev.categoryName} ${ev.discipline}'.toLowerCase();
            return ev.id.toLowerCase() == normToken ||
                ev.discipline.toLowerCase() == normToken ||
                full == normToken;
          }).toList();

          if (matched.isEmpty) {
            unmatchedEvents.add(token);
            warnings.add('Unmatched event nomination "$token".');
          } else {
            // If multiple events share discipline, try narrowing by participant's category
            final narrowed = category.isNotEmpty
                ? matched.where((e) => e.categoryName.toLowerCase() == category.toLowerCase()).toList()
                : matched;
            final chosen = narrowed.isNotEmpty ? narrowed.first : matched.first;
            final elig = AgeEligibilityService.validateParticipantForEvent(
              participant: participant,
              event: chosen,
              ageReferenceDate: tournament.effectiveAgeReferenceDate,
              ageCategories: tournament.effectiveAgeCategories,
            );
            if (!elig.isEligible) {
              errors.add('Event "${chosen.discipline}": ${elig.errors.join(' ')}');
            } else {
              warnings.addAll(elig.warnings.map((w) => 'Event "${chosen.discipline}": $w'));
              matchedEventIds.add(chosen.id);
            }
          }
        }
      }

      // Age-category sanity check if a category was provided
      if (category.isNotEmpty && age != null) {
        final matchedRule = tournament.effectiveAgeCategories
            .where((r) => r.name.toLowerCase() == category.toLowerCase())
            .firstOrNull;
        if (matchedRule != null) {
          if (matchedRule.maxAgeYears != null && age > matchedRule.maxAgeYears!) {
            errors.add('Age $age exceeds max age ${matchedRule.maxAgeYears} for category "$category".');
          }
          if (matchedRule.minAgeYears != null && age < matchedRule.minAgeYears!) {
            warnings.add('Age $age is below min age ${matchedRule.minAgeYears} for category "$category".');
          }
        }
      }

      final status = errors.isNotEmpty
          ? ImportRowStatus.rejected
          : (warnings.isNotEmpty ? ImportRowStatus.warning : ImportRowStatus.valid);

      if (status != ImportRowStatus.rejected) {
        existingSoFar.add(participant);
      }

      parsedRows.add(ParsedImportRow(
        rowNumber: rowNumber,
        status: status,
        participant: participant,
        calculatedAge: age,
        matchedEventIds: matchedEventIds,
        unmatchedEventNames: unmatchedEvents,
        errors: errors,
        warnings: warnings,
      ));
    }

    return ParticipantImportPreview(
      headers: headers,
      mapping: mapping,
      rows: parsedRows,
      includeEventNominations: includeEventNominations,
    );
  }

  /// Matches a bulk event nomination file against the existing participant registry.
  /// Strictly matches by explicit Athlete ID or Bib number (never by similar name).
  static BulkNominationPreview buildBulkNominationPreview({
    required String rawInput,
    required Tournament tournament,
  }) {
    final table = parseTable(rawInput);
    if (table.length < 2) {
      return const BulkNominationPreview(rows: []);
    }

    final headers = table.first;
    final mapping = ImportColumnMapping.autoDetect(headers);
    final rows = <NominationMatchRow>[];
    final seenPairs = <String>{
      for (final reg in tournament.eventRegistrations)
        '${reg.eventId}::${reg.participantId}',
    };

    String cell(List<String> row, int? idx) {
      if (idx == null || idx < 0 || idx >= row.length) return '';
      return row[idx].trim();
    }

    for (int i = 1; i < table.length; i++) {
      final raw = table[i];
      final athleteIdVal = cell(raw, mapping.athleteIdIndex);
      final bibVal = cell(raw, mapping.bibIndex);
      final eventNameVal = cell(raw, mapping.eventsIndex);
      final categoryVal = cell(raw, mapping.categoryIndex);
      final errors = <String>[];
      final warnings = <String>[];

      final identifier = athleteIdVal.isNotEmpty ? athleteIdVal : bibVal;
      if (identifier.isEmpty) {
        errors.add('Missing AthleteID or Bib identifier.');
      }
      if (eventNameVal.isEmpty) {
        errors.add('Missing Event Name.');
      }

      // Reliable lookup by AthleteID first, then Bib (NEVER fuzzy name matching)
      Participant? participant;
      if (athleteIdVal.isNotEmpty) {
        participant = tournament.participants
            .where((p) =>
                p.athleteId.toLowerCase() == athleteIdVal.toLowerCase() ||
                p.id.toLowerCase() == athleteIdVal.toLowerCase())
            .firstOrNull;
      }
      if (participant == null && bibVal.isNotEmpty) {
        participant = tournament.participants
            .where((p) => p.bibNumber.toLowerCase() == bibVal.toLowerCase())
            .firstOrNull;
      }
      if (identifier.isNotEmpty && participant == null) {
        errors.add('No athlete matched identifier "$identifier" in participant registry.');
      }

      // Match event
      TournamentEvent? event;
      if (eventNameVal.isNotEmpty) {
        final normEv = eventNameVal.toLowerCase();
        final matches = tournament.events.where((e) {
          final full = '${e.categoryName} ${e.discipline}'.toLowerCase();
          return e.id.toLowerCase() == normEv ||
              e.discipline.toLowerCase() == normEv ||
              full == normEv;
        }).toList();
        if (matches.isEmpty) {
          errors.add('No event matched "$eventNameVal".');
        } else if (categoryVal.isNotEmpty) {
          event = matches
                  .where((e) => e.categoryName.toLowerCase() == categoryVal.toLowerCase())
                  .firstOrNull ??
              matches.first;
        } else {
          event = matches.first;
        }
      }

      if (participant != null && event != null) {
        final pairKey = '${event.id}::${participant.id}';
        if (!seenPairs.add(pairKey)) {
          errors.add('Duplicate nomination: ${participant.name} is already registered for ${event.discipline}.');
        } else {
          final elig = AgeEligibilityService.validateParticipantForEvent(
            participant: participant,
            event: event,
            ageReferenceDate: tournament.effectiveAgeReferenceDate,
            ageCategories: tournament.effectiveAgeCategories,
          );
          errors.addAll(elig.errors);
          warnings.addAll(elig.warnings);
        }
      }

      final status = errors.isNotEmpty
          ? ImportRowStatus.rejected
          : (warnings.isNotEmpty ? ImportRowStatus.warning : ImportRowStatus.valid);

      rows.add(NominationMatchRow(
        rowNumber: i,
        status: status,
        athleteIdentifier: identifier,
        eventName: eventNameVal,
        matchedParticipant: participant,
        matchedEvent: event,
        errors: errors,
        warnings: warnings,
      ));
    }

    return BulkNominationPreview(rows: rows);
  }
}

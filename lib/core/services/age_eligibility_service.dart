import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_management_models.dart';
import 'package:truelap/core/models/tournament_models.dart';

class EligibilityCheckResult {
  final bool isEligible;
  final int? calculatedAge;
  final List<String> errors;
  final List<String> warnings;

  const EligibilityCheckResult({
    required this.isEligible,
    this.calculatedAge,
    this.errors = const [],
    this.warnings = const [],
  });
}

class DuplicateCheckResult {
  final bool isHardDuplicate;
  final String? hardReason;
  final List<String> warnings;
  final Participant? matchedParticipant;

  const DuplicateCheckResult({
    this.isHardDuplicate = false,
    this.hardReason,
    this.warnings = const [],
    this.matchedParticipant,
  });
}

/// Calculates athlete age strictly from DOB against the tournament's configured
/// reference date and validates age-category, gender, and duplicate rules.
class AgeEligibilityService {
  const AgeEligibilityService._();

  /// Parses ISO (`YYYY-MM-DD`), `DD/MM/YYYY`, or `DD-MM-YYYY` date strings safely.
  static DateTime? parseDob(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final iso = DateTime.tryParse(trimmed);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);

    final slashParts = trimmed.split(RegExp(r'[/\-.]'));
    if (slashParts.length == 3) {
      final a = int.tryParse(slashParts[0]);
      final b = int.tryParse(slashParts[1]);
      final c = int.tryParse(slashParts[2]);
      if (a != null && b != null && c != null) {
        if (a > 1900 && b >= 1 && b <= 12 && c >= 1 && c <= 31) {
          return DateTime(a, b, c);
        }
        if (c > 1900 && b >= 1 && b <= 12 && a >= 1 && a <= 31) {
          return DateTime(c, b, a);
        }
      }
    }
    return null;
  }

  /// Calculates exact age in completed years on [referenceDate].
  static int? calculateAgeYears(String dobRaw, DateTime referenceDate) {
    final dob = parseDob(dobRaw);
    if (dob == null) return null;
    if (dob.isAfter(referenceDate)) return null;
    int age = referenceDate.year - dob.year;
    if (referenceDate.month < dob.month ||
        (referenceDate.month == dob.month && referenceDate.day < dob.day)) {
      age--;
    }
    return age;
  }

  /// Normalizes common gender inputs to `'Male'`, `'Female'`, or `'Other'`.
  static String normalizeGender(String raw) {
    final g = raw.trim().toLowerCase();
    if (g == 'm' || g == 'male' || g == 'boy' || g == 'boys' || g == 'men' || g == 'man') {
      return 'Male';
    }
    if (g == 'f' || g == 'female' || g == 'girl' || g == 'girls' || g == 'women' || g == 'woman') {
      return 'Female';
    }
    if (g == 'o' || g == 'other' || g == 'open' || g == 'mixed' || g == 'non-binary') {
      return 'Other';
    }
    return '';
  }

  static bool isGenderCompatible(String athleteGender, String requiredEligibility) {
    final req = requiredEligibility.trim().toLowerCase();
    if (req.isEmpty || req == 'open' || req == 'mixed' || req == 'all') {
      return true;
    }
    final normAthlete = normalizeGender(athleteGender).toLowerCase();
    final normReq = normalizeGender(requiredEligibility).toLowerCase();
    if (normReq.isEmpty) return true;
    return normAthlete == normReq;
  }

  /// Returns all age category rules eligible for an athlete on [referenceDate].
  static List<AgeCategoryRule> eligibleCategoriesFor({
    required Participant participant,
    required DateTime referenceDate,
    required List<AgeCategoryRule> rules,
  }) {
    final age = calculateAgeYears(participant.dob, referenceDate);
    if (age == null) return const [];
    return rules.where((rule) {
      if (!isGenderCompatible(participant.gender, rule.genderEligibility)) {
        return false;
      }
      if (rule.minAgeYears != null && age < rule.minAgeYears!) return false;
      if (rule.maxAgeYears != null && age > rule.maxAgeYears!) return false;
      return true;
    }).toList();
  }

  /// Resolves the best-matching [AgeCategoryRule] for a [TournamentEvent].
  static AgeCategoryRule? findRuleForEvent(
    TournamentEvent event,
    List<AgeCategoryRule> rules,
  ) {
    if (event.ageCategoryId != null && event.ageCategoryId!.isNotEmpty) {
      final byId = rules.where((r) => r.id == event.ageCategoryId).firstOrNull;
      if (byId != null) return byId;
    }
    final normName = event.categoryName.trim().toLowerCase();
    return rules.where((r) => r.name.trim().toLowerCase() == normName).firstOrNull;
  }

  /// Validates whether [participant] is eligible to compete in [event].
  static EligibilityCheckResult validateParticipantForEvent({
    required Participant participant,
    required TournamentEvent event,
    required DateTime ageReferenceDate,
    required List<AgeCategoryRule> ageCategories,
  }) {
    final errors = <String>[];
    final warnings = <String>[];

    final age = calculateAgeYears(participant.dob, ageReferenceDate);
    if (age == null) {
      warnings.add('Invalid or missing Date of Birth (${participant.dob.isEmpty ? "blank" : participant.dob}); age could not be verified.');
    }

    // Gender check
    final effectiveGenderReq = event.genderEligibility != 'Open'
        ? event.genderEligibility
        : _inferGenderFromCategoryName(event.categoryName);
    if (!isGenderCompatible(participant.gender, effectiveGenderReq)) {
      errors.add('Gender mismatch: athlete is ${normalizeGender(participant.gender).isEmpty ? participant.gender : normalizeGender(participant.gender)}, event requires $effectiveGenderReq.');
    }

    // Age category rule check
    final rule = findRuleForEvent(event, ageCategories);
    if (rule != null && age != null) {
      if (rule.minAgeYears != null && age < rule.minAgeYears!) {
        warnings.add('Age $age is below minimum age ${rule.minAgeYears} for ${rule.name} (ref: ${ageReferenceDate.toIso8601String().split('T').first}).');
      }
      if (rule.maxAgeYears != null && age > rule.maxAgeYears!) {
        errors.add('Age $age exceeds maximum age ${rule.maxAgeYears} for ${rule.name} (ref: ${ageReferenceDate.toIso8601String().split('T').first}).');
      }
    }

    // Registration status check
    if (participant.registrationStatus == 'withdrawn') {
      errors.add('Athlete is withdrawn from the tournament.');
    } else if (participant.registrationStatus == 'disqualified') {
      errors.add('Athlete is disqualified from the tournament.');
    }

    return EligibilityCheckResult(
      isEligible: errors.isEmpty,
      calculatedAge: age,
      errors: errors,
      warnings: warnings,
    );
  }

  static String _inferGenderFromCategoryName(String categoryName) {
    final lower = categoryName.toLowerCase();
    if (lower.contains('girl') || lower.contains('women') || lower.contains('female')) {
      return 'Female';
    }
    if (lower.contains('boy') || lower.contains('men') || lower.contains('male')) {
      return 'Male';
    }
    return 'Open';
  }

  /// Checks for duplicate athlete records using explicit unique identifiers first
  /// (`athleteId`, `bibNumber`), and ONLY warns (never auto-merges) on same name+DOB+team.
  static DuplicateCheckResult checkDuplicateParticipant({
    required Participant candidate,
    required List<Participant> existing,
    String? ignoreParticipantId,
  }) {
    final warnings = <String>[];
    final candAthleteId = candidate.athleteId.trim().toLowerCase();
    final candBib = candidate.bibNumber.trim().toLowerCase();
    final candName = candidate.name.trim().toLowerCase();
    final candDob = candidate.dob.trim();
    final candTeam = candidate.teamName.trim().toLowerCase();

    for (final p in existing) {
      if (ignoreParticipantId != null && p.id == ignoreParticipantId) continue;

      final existingAthleteId = p.athleteId.trim().toLowerCase();
      if (candAthleteId.isNotEmpty && existingAthleteId.isNotEmpty && candAthleteId == existingAthleteId) {
        return DuplicateCheckResult(
          isHardDuplicate: true,
          hardReason: 'Duplicate Athlete ID "${candidate.athleteId}" (already assigned to ${p.name}).',
          matchedParticipant: p,
        );
      }

      if (candBib.isNotEmpty && p.bibNumber.trim().toLowerCase() == candBib) {
        return DuplicateCheckResult(
          isHardDuplicate: true,
          hardReason: 'Duplicate Bib #${candidate.bibNumber} (already assigned to ${p.name}).',
          matchedParticipant: p,
        );
      }

      if (candName.isNotEmpty &&
          p.name.trim().toLowerCase() == candName &&
          candDob.isNotEmpty &&
          p.dob.trim() == candDob &&
          p.teamName.trim().toLowerCase() == candTeam) {
        warnings.add('Possible duplicate: ${p.name} (Bib #${p.bibNumber}, DOB $candDob, ${p.teamName}) already exists. Not auto-merged.');
      }
    }

    return DuplicateCheckResult(warnings: warnings);
  }
}

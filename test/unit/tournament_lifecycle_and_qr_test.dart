import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/auth/tournament_rbac_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/core/services/tournament_rbac_service.dart';
import 'package:truelap/core/sync/device_session_registry.dart';
import 'package:truelap/features/devices/qr_scanner_dialog.dart';

void main() {
  group('Tournament ID, Random PIN, Close/Reopen, QR Join & Role Assignment', () {
    test('generateTournamentId produces 7-char uppercase alphanumeric IDs', () {
      final regex = RegExp(r'^[A-Z0-9]{7}$');
      final ids = List.generate(20, (_) => Tournament.generateTournamentId());
      for (final id in ids) {
        expect(regex.hasMatch(id), isTrue, reason: 'Invalid ID format: $id');
      }
      expect(ids.toSet().length, greaterThan(15));
    });

    test('generateSessionPin produces random 6-digit PINs', () {
      final regex = RegExp(r'^[0-9]{6}$');
      final pins = List.generate(20, (_) => Tournament.generateSessionPin());
      for (final pin in pins) {
        expect(regex.hasMatch(pin), isTrue, reason: 'Invalid PIN: $pin');
      }
      expect(pins.toSet().length, greaterThan(15));
    });

    test('closeTournament and reopenTournament update closed state', () async {
      final controller = TournamentRaceControlController();
      final t = Tournament(
        id: Tournament.generateTournamentId(),
        orgId: 'org_1',
        name: 'Winter Meet',
        venue: 'Track A',
        startDate: DateTime(2026, 11, 29),
        endDate: DateTime(2026, 11, 30),
        sessionPin: Tournament.generateSessionPin(),
      );
      await controller.upsertTournament(t);
      expect(controller.tournaments.first.isClosed, isFalse);

      await controller.closeTournament(t.id);
      expect(controller.tournaments.first.isClosed, isTrue);
      expect(controller.tournaments.first.closedAt, isNotNull);

      await controller.reopenTournament(t.id);
      expect(controller.tournaments.first.isClosed, isFalse);
      expect(controller.tournaments.first.closedAt, isNull);
    });

    test('QR payload encodes and decodes 7-char ID + PIN and allows joining + role assignment', () async {
      final controller = TournamentRaceControlController();
      final rbac = TournamentRbacService();

      final t = Tournament(
        id: Tournament.generateTournamentId(),
        orgId: 'org_1',
        ownerId: 'owner_1',
        name: 'QR Join Cup',
        venue: 'Stadium 1',
        startDate: DateTime(2026, 11, 29),
        endDate: DateTime(2026, 11, 30),
        sessionPin: Tournament.generateSessionPin(),
      );
      await controller.upsertTournament(t);
      rbac.registerTournamentOwner(
        tournament: t,
        creatorUserId: 'owner_1',
        creatorName: 'Director',
        creatorEmail: 'director@truelap.local',
      );

      final decoded = QrScannerDialog.decodeQrPayload(t.joinQrPayload);
      expect(decoded.tournamentId, t.id);
      expect(decoded.pin, t.sessionPin);

      final joined = await controller.joinTournamentByCode(
        tournamentId: decoded.tournamentId!,
        pin: decoded.pin!,
        tournamentName: decoded.tournamentName,
      );
      expect(joined, isNotNull);
      expect(joined!.id, t.id);

      // Enrolls joined official as viewer, then owner assigns Finish Line Operator role
      final member = rbac.joinMemberViaQr(
        tournamentId: joined.id,
        userId: 'official_99',
        displayName: 'New Official',
        email: 'official@truelap.local',
      );
      expect(member.role, TournamentRole.viewer);

      final updated = rbac.changeMemberRole(
        tournamentId: joined.id,
        actorUserId: 'owner_1',
        targetUserId: 'official_99',
        newRole: TournamentRole.finishLineOperator,
      );
      expect(updated.role, TournamentRole.finishLineOperator);
    });

    test('DeviceSessionRegistry isolates enrolled devices per tournament', () async {
      final registry = DeviceSessionRegistry.instance;
      registry.setActiveTournament('TRN_A');
      registry.clearAllDevices();
      registry.setSessionPin('111111');
      await registry.joinDeviceSession(
        pin: '111111',
        role: 'FINISH_CAMERA',
        deviceId: 'dev_cam_a',
      );
      expect(registry.devices.length, 1);

      // Switching to Tournament B must not leak Tournament A's registered devices
      registry.setActiveTournament('TRN_B');
      expect(registry.devices, isEmpty);

      // Switching back to Tournament A restores Tournament A's devices
      registry.setActiveTournament('TRN_A');
      expect(registry.devices.length, 1);
      expect(registry.devices.first.id, 'dev_cam_a');
    });
  });
}

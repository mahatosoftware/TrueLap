/// Canonical Permission Registry for TrueLap Enterprise RBAC.
/// Every permission is identified by a stable, dot-notated identifier.
class TrueLapPermissions {
  // --- Organization Level ---
  static const String organizationRead = 'organization.read';
  static const String organizationUpdate = 'organization.update';
  static const String organizationMembersManage = 'organization.members.manage';
  static const String organizationRolesManage = 'organization.roles.manage';

  // --- Event Level ---
  static const String eventRead = 'event.read';
  static const String eventCreate = 'event.create';
  static const String eventUpdate = 'event.update';
  static const String eventDelete = 'event.delete';
  static const String eventPublish = 'event.publish';
  static const String eventArchive = 'event.archive';
  static const String eventMembersManage = 'event.members.manage';

  // --- Participant & Central Registry ---
  static const String participantRead = 'participant.read';
  static const String participantCreate = 'participant.create';
  static const String participantUpdate = 'participant.update';
  static const String participantDelete = 'participant.delete';
  static const String participantImport = 'participant.import';
  static const String participantAssign = 'participant.assign';

  // --- Category & Race ---
  static const String categoryRead = 'category.read';
  static const String categoryCreate = 'category.create';
  static const String categoryUpdate = 'category.update';
  static const String categoryDelete = 'category.delete';

  static const String raceRead = 'race.read';
  static const String raceCreate = 'race.create';
  static const String raceUpdate = 'race.update';
  static const String raceDelete = 'race.delete';
  static const String raceConfigure = 'race.configure';

  // --- Track & Lanes ---
  static const String trackRead = 'track.read';
  static const String trackConfigure = 'track.configure';

  // --- Heat & Fixtures ---
  static const String heatRead = 'heat.read';
  static const String heatGenerate = 'heat.generate';
  static const String heatUpdate = 'heat.update';
  static const String heatStart = 'heat.start';
  static const String heatComplete = 'heat.complete';

  // --- Precision Timing ---
  static const String timingRead = 'timing.read';
  static const String timingConfigure = 'timing.configure';
  static const String timingStart = 'timing.start';
  static const String timingStop = 'timing.stop';
  static const String timingOverride = 'timing.override';

  // --- Camera & Evidence ---
  static const String cameraRead = 'camera.read';
  static const String cameraConfigure = 'camera.configure';
  static const String cameraPair = 'camera.pair';
  static const String cameraRecord = 'camera.record';
  static const String cameraManage = 'camera.manage';

  static const String evidenceRead = 'evidence.read';
  static const String evidenceUpload = 'evidence.upload';
  static const String evidenceExport = 'evidence.export';
  static const String evidenceAnnotate = 'evidence.annotate';

  // --- Judging & Adjudication ---
  static const String judgeReview = 'judge.review';
  static const String judgeOverride = 'judge.override';
  static const String judgeApprove = 'judge.approve';
  static const String judgeReject = 'judge.reject';
  static const String judgeEscalate = 'judge.escalate';

  // --- Results & Sign-Off ---
  static const String resultRead = 'result.read';
  static const String resultCalculate = 'result.calculate';
  static const String resultUpdate = 'result.update';
  static const String resultApprove = 'result.approve'; // Chief Judge / Referee only
  static const String resultPublish = 'result.publish';
  static const String resultRevoke = 'result.revoke';

  // --- Qualification & Finalist Progression ---
  static const String qualificationRead = 'qualification.read';
  static const String qualificationCalculate = 'qualification.calculate';
  static const String qualificationReview = 'qualification.review';
  static const String qualificationApprove = 'qualification.approve';

  // --- Display Operator & Scoreboard ---
  static const String displayRead = 'display.read';
  static const String displayControl = 'display.control';
  static const String displayConfigure = 'display.configure';

  // --- Result Display Queue & Publication Workflow ---
  static const String resultDisplayQueueRead = 'result_display.queue.read';
  static const String resultDisplayQueueClaim = 'result_display.queue.claim';
  static const String resultDisplayQueueRelease = 'result_display.queue.release';
  static const String resultDisplayQueueReorder = 'result_display.queue.reorder';
  static const String resultDisplayResultPreview = 'result_display.result.preview';
  static const String resultDisplayResultPublish = 'result_display.result.publish';
  static const String resultDisplayResultComplete = 'result_display.result.complete';
  static const String resultDisplayResultHold = 'result_display.result.hold';
  static const String resultDisplayResultCancel = 'result_display.result.cancel';
  static const String resultDisplayDeviceManage = 'result_display.device.manage';
  static const String resultDisplayHistoryRead = 'result_display.history.read';
  static const String resultDisplayResultReassign = 'result_display.result.reassign';

  // --- Team & Scoring ---
  static const String teamRead = 'team.read';
  static const String teamManage = 'team.manage';

  // --- Reports & Certificates ---
  static const String reportRead = 'report.read';
  static const String reportExport = 'report.export';

  // --- Audit Trail ---
  static const String auditRead = 'audit.read';
  static const String auditExport = 'audit.export';

  /// All canonical permissions recognized by TrueLap.
  static const Set<String> allPermissions = {
    organizationRead,
    organizationUpdate,
    organizationMembersManage,
    organizationRolesManage,
    eventRead,
    eventCreate,
    eventUpdate,
    eventDelete,
    eventPublish,
    eventArchive,
    eventMembersManage,
    participantRead,
    participantCreate,
    participantUpdate,
    participantDelete,
    participantImport,
    participantAssign,
    categoryRead,
    categoryCreate,
    categoryUpdate,
    categoryDelete,
    raceRead,
    raceCreate,
    raceUpdate,
    raceDelete,
    raceConfigure,
    trackRead,
    trackConfigure,
    heatRead,
    heatGenerate,
    heatUpdate,
    heatStart,
    heatComplete,
    timingRead,
    timingConfigure,
    timingStart,
    timingStop,
    timingOverride,
    cameraRead,
    cameraConfigure,
    cameraPair,
    cameraRecord,
    cameraManage,
    evidenceRead,
    evidenceUpload,
    evidenceExport,
    evidenceAnnotate,
    judgeReview,
    judgeOverride,
    judgeApprove,
    judgeReject,
    judgeEscalate,
    resultRead,
    resultCalculate,
    resultUpdate,
    resultApprove,
    resultPublish,
    resultRevoke,
    qualificationRead,
    qualificationCalculate,
    qualificationReview,
    qualificationApprove,
    displayRead,
    displayControl,
    displayConfigure,
    resultDisplayQueueRead,
    resultDisplayQueueClaim,
    resultDisplayQueueRelease,
    resultDisplayQueueReorder,
    resultDisplayResultPreview,
    resultDisplayResultPublish,
    resultDisplayResultComplete,
    resultDisplayResultHold,
    resultDisplayResultCancel,
    resultDisplayDeviceManage,
    resultDisplayHistoryRead,
    resultDisplayResultReassign,
    teamRead,
    teamManage,
    reportRead,
    reportExport,
    auditRead,
    auditExport,
  };

  /// Default permission templates for Organization Roles.
  static const Map<String, Set<String>> defaultOrganizationRolePermissions = {
    'ORGANIZATION_OWNER': {
      organizationRead,
      organizationUpdate,
      organizationMembersManage,
      organizationRolesManage,
      eventRead,
      eventCreate,
      eventUpdate,
      eventDelete,
      eventPublish,
      eventArchive,
      eventMembersManage,
      participantRead,
      participantCreate,
      participantUpdate,
      participantDelete,
      participantImport,
      participantAssign,
      categoryRead,
      categoryCreate,
      categoryUpdate,
      categoryDelete,
      raceRead,
      raceCreate,
      raceUpdate,
      raceDelete,
      raceConfigure,
      trackRead,
      trackConfigure,
      heatRead,
      heatGenerate,
      heatUpdate,
      timingRead,
      cameraRead,
      evidenceRead,
      resultRead,
      resultCalculate,
      resultPublish,
      qualificationRead,
      displayRead,
      displayControl,
      displayConfigure,
      teamRead,
      teamManage,
      reportRead,
      reportExport,
      auditRead,
      auditExport,
      // Note: resultApprove is intentionally OMITTED for separation of duties.
    },
    'ORGANIZATION_ADMINISTRATOR': {
      organizationRead,
      organizationUpdate,
      organizationMembersManage,
      organizationRolesManage,
      eventRead,
      eventCreate,
      eventUpdate,
      eventPublish,
      eventMembersManage,
      participantRead,
      participantCreate,
      participantUpdate,
      participantImport,
      participantAssign,
      categoryRead,
      categoryCreate,
      categoryUpdate,
      raceRead,
      raceCreate,
      raceUpdate,
      raceConfigure,
      trackRead,
      trackConfigure,
      heatRead,
      heatGenerate,
      heatUpdate,
      timingRead,
      cameraRead,
      evidenceRead,
      resultRead,
      resultCalculate,
      resultPublish,
      qualificationRead,
      displayRead,
      displayControl,
      resultDisplayQueueRead,
      resultDisplayQueueReorder,
      resultDisplayResultPreview,
      resultDisplayResultHold,
      resultDisplayResultCancel,
      resultDisplayDeviceManage,
      resultDisplayHistoryRead,
      resultDisplayResultReassign,
      teamRead,
      teamManage,
      reportRead,
      reportExport,
      auditRead,
    },
    'ORGANIZATION_MANAGER': {
      organizationRead,
      eventRead,
      eventUpdate,
      participantRead,
      participantCreate,
      participantUpdate,
      participantAssign,
      categoryRead,
      raceRead,
      trackRead,
      heatRead,
      timingRead,
      evidenceRead,
      resultRead,
      teamRead,
      reportRead,
    },
    'ORGANIZATION_MEMBER': {
      organizationRead,
      eventRead,
      participantRead,
      categoryRead,
      raceRead,
      heatRead,
      timingRead,
      resultRead,
      teamRead,
      reportRead,
    },
    'ORGANIZATION_VIEWER': {
      organizationRead,
      eventRead,
      participantRead,
      resultRead,
      teamRead,
    },
  };

  /// Default permission templates for Event-Level Official Roles.
  static const Map<String, Set<String>> defaultEventRolePermissions = {
    'EVENT_OWNER': {
      eventRead,
      eventUpdate,
      eventDelete,
      eventPublish,
      eventArchive,
      eventMembersManage,
      participantRead,
      participantAssign,
      categoryRead,
      categoryCreate,
      categoryUpdate,
      raceRead,
      raceCreate,
      raceUpdate,
      raceConfigure,
      trackRead,
      trackConfigure,
      heatRead,
      heatGenerate,
      heatUpdate,
      heatStart,
      timingRead,
      evidenceRead,
      resultRead,
      resultCalculate,
      resultPublish,
      qualificationRead,
      displayRead,
      displayControl,
      resultDisplayQueueRead,
      resultDisplayQueueReorder,
      resultDisplayResultPreview,
      resultDisplayResultHold,
      resultDisplayResultCancel,
      resultDisplayDeviceManage,
      resultDisplayHistoryRead,
      resultDisplayResultReassign,
      teamRead,
      teamManage,
      reportRead,
      reportExport,
      auditRead,
    },
    'EVENT_ORGANIZER': {
      eventRead,
      eventUpdate,
      eventPublish,
      eventMembersManage,
      participantRead,
      participantAssign,
      categoryRead,
      raceRead,
      raceConfigure,
      trackRead,
      trackConfigure,
      heatRead,
      heatGenerate,
      heatUpdate,
      heatStart,
      timingRead,
      evidenceRead,
      resultRead,
      resultCalculate,
      resultPublish,
      qualificationRead,
      displayRead,
      displayControl,
      resultDisplayQueueRead,
      resultDisplayQueueReorder,
      resultDisplayResultPreview,
      resultDisplayResultHold,
      resultDisplayResultCancel,
      resultDisplayDeviceManage,
      resultDisplayHistoryRead,
      resultDisplayResultReassign,
      teamRead,
      teamManage,
      reportRead,
      reportExport,
    },
    'RACE_MANAGER': {
      eventRead,
      participantRead,
      categoryRead,
      raceRead,
      raceConfigure,
      trackRead,
      trackConfigure,
      heatRead,
      heatGenerate,
      heatUpdate,
      heatStart,
      timingRead,
      evidenceRead,
      resultRead,
      resultCalculate,
      qualificationRead,
      qualificationCalculate,
      teamRead,
    },
    'CHIEF_JUDGE': {
      eventRead,
      participantRead,
      raceRead,
      heatRead,
      timingRead,
      cameraRead,
      evidenceRead,
      evidenceAnnotate,
      evidenceExport,
      judgeReview,
      judgeOverride,
      judgeApprove,
      judgeReject,
      judgeEscalate,
      resultRead,
      resultCalculate,
      resultUpdate,
      resultApprove, // Authorized to legally seal official results
      resultPublish,
      qualificationRead,
      qualificationReview,
      qualificationApprove,
      resultDisplayQueueRead,
      resultDisplayResultPreview,
      resultDisplayHistoryRead,
      resultDisplayResultCancel,
      auditRead,
    },
    'JUDGE': {
      eventRead,
      participantRead,
      raceRead,
      heatRead,
      timingRead,
      cameraRead,
      evidenceRead,
      evidenceAnnotate,
      judgeReview,
      judgeOverride,
      judgeApprove, // Signs provisional heat results
      judgeReject,
      judgeEscalate,
      resultRead,
      qualificationRead,
    },
    'TIMING_OPERATOR': {
      eventRead,
      raceRead,
      heatRead,
      heatStart,
      heatComplete,
      timingRead,
      timingConfigure,
      timingStart,
      timingStop,
      timingOverride,
      evidenceRead,
      resultRead,
      resultCalculate,
    },
    'STARTER': {
      eventRead,
      raceRead,
      heatRead,
      heatStart,
      timingRead,
      timingStart,
    },
    'CAMERA_OPERATOR': {
      eventRead,
      raceRead,
      heatRead,
      cameraRead,
      cameraConfigure,
      cameraPair,
      cameraRecord,
      cameraManage,
      evidenceRead,
      evidenceUpload,
    },
    'DISPLAY_OPERATOR': {
      eventRead,
      raceRead,
      heatRead,
      resultRead,
      displayRead,
      displayControl,
      displayConfigure,
      resultDisplayQueueRead,
      resultDisplayQueueClaim,
      resultDisplayQueueRelease,
      resultDisplayResultPreview,
      resultDisplayResultPublish,
      resultDisplayResultComplete,
      resultDisplayResultHold,
      resultDisplayHistoryRead,
      teamRead,
    },
    'EVENT_VIEWER': {
      eventRead,
      raceRead,
      heatRead,
      resultRead,
      teamRead,
      displayRead,
    },
  };
}

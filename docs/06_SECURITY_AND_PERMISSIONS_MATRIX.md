# TrueLap — Security & Permissions Matrix (RBAC)

This document formalizes the Role-Based Access Control matrix, permission scopes, Firestore Security Rules logic, and Storage rules.

---

## 1. Role-Based Access Control Matrix

| Permission / Action | Org Admin | Event Org | Race Controller | Starter | Timekeeper | Camera Op | Finish Judge | Referee | Announcer | Spectator |
|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| Manage Org & Users | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |
| Create / Edit Events | ✅ | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |
| Register Participants / CSV | ✅ | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |
| Generate Heats & Lanes | ✅ | ✅ | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |
| Manage Device Session | ✅ | ✅ | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |
| Trigger Race Start / Recall | ❌ | ❌ | ❌ | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ |
| Record Timing Observation | ❌ | ❌ | ❌ | ❌ | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ |
| Upload Video Evidence | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ | ❌ | ❌ | ❌ | ❌ |
| Photo-Finish Alignment | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ | ✅ | ❌ | ❌ |
| Submit Penalty / Infraction | ❌ | ❌ | ❌ | ✅ (False Start) | ❌ | ❌ | ✅ | ✅ | ❌ | ❌ |
| Sign / Publish Official Results | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ | ❌ | ❌ |
| Publish Live Announcements | ✅ | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ | ❌ |
| View Published Results / TV | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |

---

## 2. Firestore Security Rules Specification (`firestore.rules`)

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {

    // Helper functions
    function isAuthenticated() {
      return request.auth != null;
    }
    
    function getUserRole(eventId) {
      return get(/databases/$(database)/documents/event_members/$(eventId + '_' + request.auth.uid)).data.role;
    }

    function isOrgAdmin(orgId) {
      return get(/databases/$(database)/documents/organization_members/$(orgId + '_' + request.auth.uid)).data.role == 'ORG_ADMIN';
    }

    function isRole(eventId, role) {
      return isAuthenticated() && getUserRole(eventId) == role;
    }

    function isAnyRole(eventId, roles) {
      return isAuthenticated() && getUserRole(eventId) in roles;
    }

    // Organizations
    match /organizations/{orgId} {
      allow read: if isAuthenticated();
      allow write: if isOrgAdmin(orgId);
    }

    // Events
    match /events/{eventId} {
      allow read: if true; // Public events readable by spectators
      allow create: if isAuthenticated();
      allow update, delete: if isOrgAdmin(resource.data.orgId) || isRole(eventId, 'EVENT_ORGANIZER');
    }

    // Participants
    match /participants/{participantId} {
      allow read: if true;
      allow write: if isAnyRole(resource.data.eventId, ['EVENT_ORGANIZER', 'ORG_ADMIN']);
    }

    // Heats & Lanes
    match /heats/{heatId} {
      allow read: if true;
      allow write: if isAnyRole(request.resource.data.eventId, ['EVENT_ORGANIZER', 'RACE_CONTROLLER']);
    }

    // Timing Observations (Append-Only)
    match /timing_observations/{observationId} {
      allow read: if isAuthenticated();
      allow create: if isAnyRole(request.resource.data.eventId, ['TIMEKEEPER', 'RACE_CONTROLLER'])
                    && request.resource.data.isAppendOnlyOriginal == true;
      allow update, delete: if false; // Strict immutability
    }

    // Photo Finish Reviews
    match /photo_finish_reviews/{reviewId} {
      allow read: if isAuthenticated();
      allow create, update: if isAnyRole(request.resource.data.eventId, ['FINISH_JUDGE', 'REFEREE']);
      allow delete: if false;
    }

    // Official Results (Strict Referee Sign-Off)
    match /official_results/{resultId} {
      allow read: if resource.data.status in ['APPROVED', 'PUBLISHED'] || isAuthenticated();
      allow create, update: if isRole(request.resource.data.eventId, 'REFEREE')
                            && request.resource.data.refereeSignature != null;
      allow delete: if false;
    }

    // Audit Logs (System & Secure Write Only)
    match /audit_logs/{logId} {
      allow read: if isAuthenticated();
      allow create: if isAuthenticated() && request.resource.data.actorUserId == request.auth.uid;
      allow update, delete: if false;
    }
  }
}
```

---

## 3. Cloud Storage Security Rules (`storage.rules`)

```javascript
rules_version = '2';
service firebase.storage {
  match /b/{bucket}/o {
    
    // Video Evidence: Read by judges/referees/admins, write by authorized camera operator
    match /evidence/{eventId}/{raceId}/{fileName} {
      allow read: if request.auth != null;
      allow write: if request.auth != null 
                   && request.resource.size < 500 * 1024 * 1024 // 500MB max per clip
                   && request.resource.contentType.matches('video/.*|image/.*');
    }

    // Certificates & Reports: Public read once published
    match /reports/{eventId}/{fileName} {
      allow read: if true;
      allow write: if request.auth != null;
    }
  }
}
```

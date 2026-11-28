# TrueLap – Tournament Role & Permission Matrix

Every tournament has **one active primary Owner** (`ownerId`) assigned automatically at creation. Any user without an explicit, active `TournamentMembership` defaults to **Viewer** (strictly read-only). Unspecified permissions are **denied by default**.

## 1. Role & Permission Matrix

| Capability | Owner | Administrator | Race Manager | Starter Operator | Finish Line Operator | Chief Judge | Viewer (Default) |
|---|---|---|---|---|---|---|---|
| View scoreboard | Yes | Yes | Yes | Yes | Yes | Yes | Yes |
| View results | Yes | Yes | Yes | Yes | Yes | Yes | Published only |
| Manage tournament | Yes | Limited | No | No | No | No | No |
| Manage categories / events | Yes | Yes | Limited | No | No | No | No |
| Manage participants | Yes | Yes | Limited | No | No | No | No |
| Generate heats | Yes | Yes | Yes | No | No | No | No |
| Manage schedule | Yes | Yes | Yes | No | No | No | No |
| Start race (Starter) | Yes | Configurable | Configurable | Yes | No | No | No |
| Capture photo finish | Yes | Configurable | Configurable | No | Yes | No | No |
| Approve results | Yes | Configurable | No | No | No | Yes | No |
| Publish results | Yes | Configurable | No | No | No | Yes | No |
| Manage members & invitations | Yes | Configurable | No | No | No | No | No |
| Manage devices | Yes | Configurable | Limited | No | No | No | No |
| Transfer ownership | Yes | No | No | No | No | No | No |
| Archive / close tournament | Yes | Configurable | No | No | No | No | No |
| View audit log | Yes | Yes | No | No | No | Yes | No |

### Legend
- **Yes**: Granted by default in the role template.
- **No**: Denied by default.
- **Limited**: Only specific sub-permissions are granted by default (e.g., Administrator can edit tournament details/settings but cannot transfer ownership or archive unless explicitly granted; Race Manager can update schedules/lanes and coordinate devices without full device/tournament admin).
- **Configurable**: Denied by default unless explicitly granted via `customPermissions` by the Owner (or an Administrator acting within their own authority).

---

## 2. Granular Permission Identifiers

| Permission ID | Description |
|---|---|
| `tournament.scoreboard.view` | View public live scoreboard and medal tally |
| `tournament.results.view_published` | View published official results |
| `tournament.results.view_all` | View provisional, disputed, and unpublished heat results |
| `tournament.manage.details` | Edit tournament name, venue, dates, and track configuration |
| `tournament.manage.archive` | Archive or close the tournament |
| `tournament.ownership.transfer` | Transfer primary tournament ownership (Owner only, requires explicit confirmation) |
| `tournament.categories.manage` | Create, edit, and delete categories and events |
| `tournament.participants.manage` | Add, edit, import, and remove participants |
| `tournament.heats.generate` | Generate and re-seed heats and qualification rounds |
| `tournament.schedule.manage` | Manage race schedule and lane assignments |
| `tournament.race.control` | Access Race Control workspace and advance heats |
| `tournament.race.start` | Access Starter interface and trigger official race start ($T_0$) |
| `tournament.photo.capture` | Access Finish Line Camera and capture/associate finish evidence |
| `tournament.results.approve` | Approve official results, record DSQs, and resolve ties/disputes |
| `tournament.results.publish` | Publish official results to public scoreboard |
| `tournament.members.manage` | Invite members, assign roles, customize permissions, suspend/remove members |
| `tournament.devices.coordinate` | View device readiness and coordinate Starter / Photo Finish sessions |
| `tournament.devices.admin` | Register, replace Starter singleton, or remove devices in Device Hub |
| `tournament.audit.view` | View tournament audit trail |

---

## 3. Critical Security Invariants

1. **Default Viewer Access:** Non-members (even authenticated users with the tournament ID or shared link) resolve to `Viewer` and can only read published results and public scoreboard data.
2. **Single Primary Owner:** Exactly one active `ownerId` exists per tournament. Administrators cannot promote themselves or others to Owner, and cannot remove or demote the Owner.
3. **No Privilege Escalation:** No member may grant permissions they do not personally hold. Clients cannot self-modify `role` or `customPermissions`.
4. **Validated Invitations:** Receiving an invitation grants zero permissions until the invitation is accepted with a valid, unexpired, unrevoked single-use token.
5. **Append-Only Audit Trail:** Every ownership transfer, invitation, acceptance, role/permission update, member removal, and race/result mutation is recorded in `TournamentAuditLog`.

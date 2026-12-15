# Data model

Conventions for every synced record: `id` (UUID, made on the client), `updatedAt`, `rev` (assigned by the server, nil until first sync), `deletedAt` (tombstone). Relationships are stored as ids so the same shape works in SwiftData and SQLite. Enums are stored as strings. Weights are stored in pounds, distances in metres, durations in seconds.

Phase 1 added a few fields not listed below (`PlannedSession.dayOffset`, `detail`, `place`; `PlannedBlock.setRestSeconds`; `WorkoutLog.plannedSessionId`, `name`; `loggedAt` on set, climb and hang logs) and stores progression on `PlannedExercise` instead of a separate `ProgressionRule`. See `DECISIONS.md` Phase 1, items 2 to 4. `App/ChalkCore/Store/Schema.swift` is the source of truth.

## 1. Settings

`Settings` (singleton)
- `weekStartsOn` (monday), `weeklySessionTarget` (5)
- `units` (lb), `gradeSystems` (V-scale, YDS)
- `recoveryGreenMin` (67), `recoveryRedMax` (33), `shortSleepHours` (5)
- `reminderLeadMinutes` (30), `weeklySummaryTime`
- `shoulderMode` (advisory / autoSubstitute), `shoulderAutoUntil` (date, set by a pain check-in)

## 2. Library

`Exercise`
- `name`, `category` (lift / climbStrength / prehab / mobility)
- `equipment`, `muscleGroups[]`
- `shoulderRisk` (none / caution / avoid), `substitutionIds[]` (ordered), `cautionNote`
- `isMainLiftEligible`, `defaultIncrement`
- `harderId`, `easierId` (optional, schema 5): the next rung up and down (rules G1, G2).
- `pattern` (optional, schema 4): one of the 20 movement patterns (squat, hinge, lunge, horizontalPush, pushUp, verticalPush, horizontalPull, verticalPull, hang, campus, carry, curl, tricepsExtension, lateralRaise, externalRotation, pullApart, trunkFlexion, antiRotation, plank, stretch). Inferred from the name when missing. Picks the figure, the body-area filter and the default prescription.

`ProgressionRule`
- `type` (doubleProgression / linear / rpeAutoregulated / hangLoadStep / prehabStage)
- `repMin`, `repMax`, `increment`, `rpeTarget`, `missesBeforeDeload` (3), `deloadPercent` (10)

## 3. Plan

`Plan` 1→n `PlanWeek` 1→n `PlannedSession` 1→n `PlannedBlock` 1→n `PlannedExercise`

`Plan`: `name`, `goal`, `startDate`, `isActive`, `author` (claude / user / seed), `notes`

`PlanWeek`: `planId`, `index`, `startDate`, `focus`, `isDeload`

`PlannedSession`
- `weekId`, `order`, `name`, `kind` (lift / climb / prehab / minimum)
- `intensity` (hard / moderate / easy), `priority` (1 highest), `estimatedMinutes`
- `stressesShoulder`, `stressesFingers`
- `notes`

`PlannedBlock`: `sessionId`, `order`, `type` (warmup / mainLift / accessory / shoulderAccessory / limitBoulder / volume / routes / hangboard / board / campus / circuit / openClimb / cooldown), `notes`. Climbing blocks carry `targetGrade`, `targetMinutes`; hangboard blocks carry `edgeMm`, `grip`, `loadLb`, `hangSeconds`, `restSeconds`, `reps`, `sets`.

`PlannedExercise`: `blockId`, `order`, `exerciseId`, `sets`, `repMin`, `repMax`, `targetLoadLb` (optional), `rpeTarget`, `restSeconds`, `progressionRuleId`

`PrehabTrack` 1→n `PrehabStage`
- Track: `name`, `currentStageIndex`, `cleanSessionsInARow`
- Stage: `index`, `name`, `exercises[]` (exercise, sets, reps or seconds, load), `advanceAfterCleanSessions` (2)

Schema 5 adds to `Plan`: `phases` (array of build / intensify / deload / maintain, one per week, repeating; nil means build, build, intensify, deload), `blockStart` (the Monday it counts from; nil means the start date) and `focusNote`. `PlanWeek` gains `phase` (overrides the pattern for that template week).

Schema 6 adds `circuit` to `PlannedBlock` (rounds / everyInterval / timed; nil for other blocks). A circuit keeps its numbers in the hangboard fields: rounds in `sets`, problems or intervals a round in `reps`, work seconds in `hangSeconds`, rest between intervals in `restSeconds`, rest between rounds in `setRestSeconds`. The server's `circuit` input on `upsert_session` takes them by name and maps them.

Schema 7 (Phase 10, `docs/SWIMMING.md`) adds `swim` to `SessionKind` (a swim-only workout) and to `BlockType` (one swim set, placed after the lifting in a lift session). `PlannedBlock` gains `swimRole` (warmup / drill / main / kick / cooldown / test), `swimStroke` (free / back / breast / kick / pull / drill / choice), `swimDistanceM` (metres per repeat), `swimEffort` (easy / steady / css / fast / test), `swimGear` (kickboard / pullBuoy / snorkel / paddles) and `swimDrill` (a drill card id). A swim set keeps repeats in `reps`, rest after each repeat in `restSeconds` and an optional send-off in `hangSeconds`. The server's `swim` input on `upsert_session` takes them by name and maps them.

`ProgressionStep` (schema 5): a suggested change of move. `exerciseId`, `toExerciseId`, `kind` (up / sideways / down), `reason`, `status` (suggested / accepted / dismissed / undone), `changedPlannedExerciseIds` (for undo), `createdAt`, `decidedAt`. Phone-written; synced last-write-wins.

## 4. Schedule

`ScheduledSession`
- `plannedSessionId`, `date`
- `startAt`, `endAt` (nullable; owned by Claude), `plannerEventId`
- `status` (planned / inProgress / done / partial / minimum / skipped / missed / dropped); owned by the phone
- `origin` (plan / claude / user / engine)

`AdaptationEvent` (overlay; the base plan is never changed by the engine)
- `scheduledSessionId`, `createdAt`
- `kind` (scale / swap / move / merge / drop / substitute / toMinimum)
- `ruleId` (for example `R2`, see `ADAPTATION.md`)
- `inputs` (JSON: recovery score, band, sleep hours, source, pain score, and so on)
- `before`, `after` (JSON summaries used to render "what changed")
- `message`, `undoneAt`

The effective session for a day is the planned session with all its events that are not undone applied in order.

## 5. Logs

`WorkoutLog`
- `scheduledSessionId` (optional), `kind`, `startedAt`, `endedAt`
- `sessionRPE`, `notes`, `isMinimum`, `entryMode` (live / quick)
- `activityId` (optional link to an imported activity covering the same time)

`SetLog`: `workoutLogId`, `exerciseId`, `order`, `reps`, `weightLb`, `rpe`, `isWarmup`, `plannedExerciseId` (optional), `substitutedForExerciseId` (optional)

`ClimbLog`: `workoutLogId`, `order`, `discipline` (boulder / topRope / lead / sprayWall), `gradeSystem` (v / yds), `gradeLabel` ("V4", "5.11a"), `gradeIndex` (number for charts), `attempts`, `sent`, `sendStyle` (flash / onsight / redpoint / none), `angle`, `name`, `plannedBlockId` (schema 6, optional: the circuit or climbing block it was logged in)

`SwimLog` (schema 7): `workoutLogId`, `plannedBlockId` (optional: the swim block it was logged against), `order`, `stroke`, `reps`, `distanceM` (per repeat), `seconds` (for the whole set, optional), `restSeconds`, `rpe`, `strokesPer25`, `continuous` (swum without stopping; a single repeat by default), `note`, `drill` (schema 8, optional: the drill card id when the set was a drill), `feel` (schema 8, optional: 1 to 5, how the drill felt). A swim in a lift workout belongs to that log and never adds a session.

`HangLog`: `workoutLogId`, `order`, `edgeMm`, `grip` (halfCrimp / openHand / threeFingerDrag / fullCrimp / sloper / jug), `loadLb` (negative for assisted), `hangSeconds`, `restSeconds`, `repsPlanned`, `repsDone`

`ShoulderCheckIn`: `date`, `pain` (0 to 10), `note`, `workoutLogId` (optional)

`WorkoutLogItem` (schema 4): a change made to one workout while doing it, never to the plan. `workoutLogId`, `kind` (add / swap / skip), `order`, `exerciseId` (the move added or swapped in), `replacesStepId` (the step a swap or skip applies to), and for an add: `sets`, `repMin`, `repMax`, `rpeTarget`, `restSeconds`. Sets logged on an added move carry the item's id as `plannedExerciseId`. A workout with no `plannedSessionId` is one started from nothing; all its moves are add items. Phone-written; synced last-write-wins.

## 6. Recovery

`RecoverySnapshot` (one per date and source)
- `date`, `source` (whoop / estimate)
- `score` (0 to 100), `band` (green / yellow / red)
- `hrvMs`, `restingHR`, `sleepSeconds`, `sleepPerformance`, `priorDayStrain`

## 7. Imported activities

Schema version 2; version 3 adds `maxHR` and `hrZoneSeconds`. Written by the server's deduplication; see DECISIONS.md, Phase 4.

`Activity` (canonical, deduplicated)
- `sport` (run / ride / walk / hike / swim / snowboard / ski / climb / strength / yoga / cardio / other), `sportFamily` (run / ride / foot / swim / snow / climb / gym / other), `name`
- `startAt`, `endAt`, `movingSeconds`, `distanceM`, `elevationM`, `avgHR`, `maxHR`, `hrZoneSeconds` (seconds in Whoop zones 0 to 5), `strain`, `calories`
- `sources` (which providers saw it), `workoutLogId` (set when it is also a Chalk log; it then counts once, as the log)
- `countsTowardConsistency` (true by default; the one field the phone may change)

`ActivitySource` n→1 `Activity`
- `source` (health / whoop / strava), `externalId`, `healthSourceBundleId`
- the same workout fields as it recorded them, and `activityId` once grouped
- No raw payload is kept; the mapped fields are enough to regroup.

## 8. Consistency

`WeeklyReview` (frozen when the week closes)
- `weekStart`, `plannedSessions`, `targetAfterAdjustments`, `doneSessions`, `minimumSessions`
- `adherence`, `rawAdherence`, `minutes`, `streakAtClose`
- `adaptationEventIds[]`, `prs` (JSON), `importedActivityIds[]`, `notes`

## 9. Derived, never stored

Computed in `ChalkKit` (and mirrored in `server/src/metrics.ts`, both checked against `shared/vectors/`):

- **Sessions per week:** workout logs plus imported activities that count, one per calendar day per sport family after dedup (`Consistency.importedSessions`). Imported activities never fill a planned session.
- **Plan adherence:** done or minimum sessions divided by the week's target after adjustments. Raw adherence uses the original plan.
- **Minutes per week:** logged minutes plus imported moving time.
- **Daily streak:** consecutive days ending today or yesterday where the day's plan was met. A rest day or an engine-dropped day keeps the streak; a missed session breaks it. A minimum workout counts.
- **PRs:** per exercise, best weight at each rep count and best estimated 1RM (Epley); per climbing discipline, hardest send and hardest flash; per hang setup, heaviest completed set.
- **Last time:** the most recent sets for an exercise, shown inline while logging.

## 10. Server-only and device-only

Server: `IntegrationAccount` (provider, encrypted tokens, `expiresAt`, import cursor), `AccessToken` (hash, scope, label), `ChangeLog` (entity, id, rev, actor, at, losing payload on conflict), `AppliedMutation` (mutation id).

Device: `OutboxItem` (ordered mutations), `SyncCursor`, HealthKit anchors.

## 11. Migration posture

`VersionedSchema` and a `SchemaMigrationPlan` from the first commit, because Phase 1 data has to survive into Phase 3 sync. Additive changes only between phases where possible. JSON export is the safety net before any migration that is not lightweight.

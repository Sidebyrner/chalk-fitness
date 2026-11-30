import { randomUUID } from 'node:crypto';
import type { Mutation } from '../src/sync.js';

const id = () => randomUUID().toUpperCase();
const at = '2026-11-23T12:00:00Z';

/**
 * What a phone pushes on its first sync, trimmed: a few exercises, a plan whose week
 * starts Monday 23 November 2026, two sessions, the minimum workout, the prehab track
 * and settings. Field names follow the app's codec.
 */
export function phoneSeed() {
  const ex = {
    pullUp: id(), ohp: id(), landmine: id(), row: id(), facePull: id(), squat: id(), bandPull: id(),
  };
  const planId = id(), weekId = id();
  const upper = id(), climb = id(), lower = id(), minimum = id();
  const b = { upperMain: id(), upperShoulder: id(), climbLimit: id(), climbHang: id(), lowerMain: id(), minShoulder: id() };
  const trackId = id();
  const records: { entity: string; id: string; data: Record<string, unknown> }[] = [
    { entity: 'exercises', id: ex.pullUp, data: { name: 'Weighted pull-up', category: 'climbStrength', equipment: 'Pull-up bar', muscleGroups: [], shoulderRisk: 'none', substitutionIds: [], cautionNote: '', measure: 'reps', defaultIncrement: 5, cue: '' } },
    { entity: 'exercises', id: ex.landmine, data: { name: 'Landmine press', category: 'lift', equipment: 'Landmine', muscleGroups: [], shoulderRisk: 'none', substitutionIds: [], cautionNote: '', measure: 'reps', defaultIncrement: 5, cue: '' } },
    { entity: 'exercises', id: ex.ohp, data: { name: 'Overhead press', category: 'lift', equipment: 'Barbell', muscleGroups: [], shoulderRisk: 'caution', substitutionIds: [ex.landmine], cautionNote: 'Hard on an AC joint.', measure: 'reps', defaultIncrement: 5, cue: '' } },
    { entity: 'exercises', id: ex.row, data: { name: 'Chest-supported row', category: 'lift', equipment: 'Dumbbells', muscleGroups: [], shoulderRisk: 'none', substitutionIds: [], cautionNote: '', measure: 'reps', defaultIncrement: 5, cue: '' } },
    { entity: 'exercises', id: ex.facePull, data: { name: 'Face pull', category: 'prehab', equipment: 'Cable', muscleGroups: [], shoulderRisk: 'none', substitutionIds: [], cautionNote: '', measure: 'reps', defaultIncrement: 2.5, cue: '' } },
    { entity: 'exercises', id: ex.squat, data: { name: 'Safety-bar squat', category: 'lift', equipment: 'Safety bar', muscleGroups: [], shoulderRisk: 'none', substitutionIds: [], cautionNote: '', measure: 'reps', defaultIncrement: 5, cue: '' } },
    { entity: 'exercises', id: ex.bandPull, data: { name: 'Band pull-apart', category: 'prehab', equipment: 'Band', muscleGroups: [], shoulderRisk: 'none', substitutionIds: [], cautionNote: '', measure: 'reps', defaultIncrement: 0, cue: '' } },
    { entity: 'settings', id: id(), data: { weeklySessionTarget: 5, recoveryGreenMin: 67, recoveryRedMax: 33, shortSleepHours: 5, reminderLeadMinutes: 30, shoulderMode: 'advisory', shoulderAutoUntil: null } },
    { entity: 'plans', id: planId, data: { name: 'Base block', goal: 'Consistency', startDate: '2026-11-23T05:00:00Z', isActive: true, author: 'seed', notes: '' } },
    { entity: 'planWeeks', id: weekId, data: { planId, index: 0, focus: '', isDeload: false } },
    { entity: 'plannedSessions', id: upper, data: { weekId, dayOffset: 0, order: 0, name: 'Upper pull', detail: 'with shoulder work', kind: 'lift', intensity: 'hard', priority: 1, estimatedMinutes: 55, stressesShoulder: true, stressesFingers: false, place: 'Commercial gym', notes: '' } },
    { entity: 'plannedSessions', id: climb, data: { weekId, dayOffset: 1, order: 1, name: 'Limit climbing', detail: '', kind: 'climb', intensity: 'hard', priority: 1, estimatedMinutes: 100, stressesShoulder: false, stressesFingers: true, place: 'Climbing gym', notes: '' } },
    { entity: 'plannedSessions', id: lower, data: { weekId, dayOffset: 3, order: 3, name: 'Lower body', detail: '', kind: 'lift', intensity: 'moderate', priority: 2, estimatedMinutes: 55, stressesShoulder: false, stressesFingers: false, place: 'Commercial gym', notes: '' } },
    { entity: 'plannedSessions', id: minimum, data: { weekId, dayOffset: null, order: 99, name: 'The 12 minute version', detail: '', kind: 'minimum', intensity: 'easy', priority: 3, estimatedMinutes: 12, stressesShoulder: false, stressesFingers: false, place: 'Anywhere', notes: '' } },
    { entity: 'plannedBlocks', id: b.upperMain, data: { sessionId: upper, order: 0, type: 'mainLift', notes: '' } },
    { entity: 'plannedBlocks', id: b.upperShoulder, data: { sessionId: upper, order: 1, type: 'shoulderAccessory', notes: '' } },
    { entity: 'plannedBlocks', id: b.climbHang, data: { sessionId: climb, order: 0, type: 'hangboard', notes: '', edgeMm: 20, grip: 'halfCrimp', loadLb: 0, hangSeconds: 7, restSeconds: 3, reps: 6, sets: 4, setRestSeconds: 180 } },
    { entity: 'plannedBlocks', id: b.climbLimit, data: { sessionId: climb, order: 1, type: 'limitBoulder', notes: '', targetGrade: 'V5', targetMinutes: 45 } },
    { entity: 'plannedBlocks', id: b.lowerMain, data: { sessionId: lower, order: 0, type: 'mainLift', notes: '' } },
    { entity: 'plannedBlocks', id: b.minShoulder, data: { sessionId: minimum, order: 0, type: 'shoulderAccessory', notes: '' } },
    { entity: 'plannedExercises', id: id(), data: { blockId: b.upperMain, order: 0, exerciseId: ex.pullUp, sets: 3, repMin: 5, repMax: 7, rpeTarget: 8, restSeconds: 150, progression: 'doubleProgression' } },
    { entity: 'plannedExercises', id: id(), data: { blockId: b.upperMain, order: 1, exerciseId: ex.ohp, sets: 3, repMin: 6, repMax: 8, rpeTarget: 8, restSeconds: 150, progression: 'doubleProgression' } },
    { entity: 'plannedExercises', id: id(), data: { blockId: b.upperShoulder, order: 0, exerciseId: ex.facePull, sets: 3, repMin: 12, repMax: 15, restSeconds: 60, progression: 'doubleProgression' } },
    { entity: 'plannedExercises', id: id(), data: { blockId: b.lowerMain, order: 0, exerciseId: ex.squat, sets: 3, repMin: 5, repMax: 7, rpeTarget: 8, restSeconds: 180, progression: 'doubleProgression' } },
    { entity: 'plannedExercises', id: id(), data: { blockId: b.minShoulder, order: 0, exerciseId: ex.bandPull, sets: 2, repMin: 15, repMax: 15, restSeconds: 30, progression: 'none' } },
    { entity: 'prehabTracks', id: trackId, data: { name: 'Shoulder', currentStageIndex: 1, cleanSessionsInARow: 0 } },
    { entity: 'prehabStages', id: id(), data: { trackId, index: 0, name: 'Control', advanceAfterCleanSessions: 2, items: [{ exerciseId: ex.bandPull, sets: 2, amount: 15 }] } },
    { entity: 'prehabStages', id: id(), data: { trackId, index: 1, name: 'Load', advanceAfterCleanSessions: 2, items: [{ exerciseId: ex.facePull, sets: 3, amount: 15 }] } },
  ];
  const mutations: Mutation[] = records.map((r) => ({
    mutationId: `${r.id}-${at}`,
    entity: r.entity,
    id: r.id,
    baseRev: null,
    updatedAt: at,
    data: { ...r.data, updatedAt: at, deletedAt: null },
  }));
  return { mutations, ex, planId, weekId, sessions: { upper, climb, lower, minimum }, trackId };
}

export const mutation = (entity: string, recId: string, data: Record<string, unknown>, updatedAt: string, baseRev: number | null = null): Mutation => ({
  mutationId: `${recId}-${updatedAt}-${Math.random()}`,
  entity,
  id: recId,
  baseRev,
  updatedAt,
  data: { ...data, updatedAt, deletedAt: data.deletedAt ?? null },
});

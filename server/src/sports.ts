/**
 * Sports as Chalk names them, and the families deduplication compares. Each source's
 * own names map here: Strava's sport_type, Whoop's sport_name, and the phone maps
 * HealthKit's activity types before upload (App/ChalkCore/Services/HealthWorkouts.swift).
 */

export const SPORTS = [
  'run', 'ride', 'walk', 'hike', 'swim', 'snowboard', 'ski', 'climb', 'strength', 'yoga', 'cardio', 'other',
] as const;
export type Sport = (typeof SPORTS)[number];

export type Family = 'run' | 'ride' | 'foot' | 'swim' | 'snow' | 'climb' | 'gym' | 'other';

export function family(sport: string): Family {
  switch (sport) {
    case 'run': return 'run';
    case 'ride': return 'ride';
    case 'walk':
    case 'hike': return 'foot';
    case 'swim': return 'swim';
    case 'snowboard':
    case 'ski': return 'snow';
    case 'climb': return 'climb';
    case 'strength':
    case 'yoga':
    case 'cardio': return 'gym';
    default: return 'other';
  }
}

const STRAVA: Record<string, Sport> = {
  Run: 'run', TrailRun: 'run', VirtualRun: 'run',
  Ride: 'ride', MountainBikeRide: 'ride', GravelRide: 'ride', EBikeRide: 'ride', EMountainBikeRide: 'ride', VirtualRide: 'ride', Velomobile: 'ride',
  Walk: 'walk', Hike: 'hike',
  Swim: 'swim',
  Snowboard: 'snowboard', AlpineSki: 'ski', BackcountrySki: 'ski', NordicSki: 'ski', Snowshoe: 'hike',
  RockClimbing: 'climb',
  WeightTraining: 'strength', Crossfit: 'strength',
  Yoga: 'yoga', Pilates: 'yoga',
  Elliptical: 'cardio', StairStepper: 'cardio', Rowing: 'cardio', HighIntensityIntervalTraining: 'cardio', Workout: 'cardio',
};

export function stravaSport(sportType: string | undefined): Sport {
  return (sportType && STRAVA[sportType]) || 'other';
}

/** Whoop v2 sport names are lower case words, e.g. "running", "rock climbing". */
export function whoopSport(name: string | undefined): Sport {
  const n = (name ?? '').toLowerCase();
  if (/climb|bouldering/.test(n)) return 'climb';
  if (/snowboard/.test(n)) return 'snowboard';
  if (/ski/.test(n)) return 'ski';
  if (/run/.test(n)) return 'run';
  if (/cycl|bik|spin/.test(n)) return 'ride';
  if (/hik|ruck/.test(n)) return 'hike';
  if (/walk/.test(n)) return 'walk';
  if (/swim/.test(n)) return 'swim';
  if (/weight|power|strength|functional|crossfit/.test(n)) return 'strength';
  if (/yoga|pilates|stretch/.test(n)) return 'yoga';
  if (/elliptical|row|stair|hiit|cardio/.test(n)) return 'cardio';
  return 'other';
}

export const SPORT_LABEL: Record<string, string> = {
  run: 'Run', ride: 'Ride', walk: 'Walk', hike: 'Hike', swim: 'Swim', snowboard: 'Snowboarding', ski: 'Skiing',
  climb: 'Climbing', strength: 'Strength', yoga: 'Yoga', cardio: 'Cardio', other: 'Activity',
};

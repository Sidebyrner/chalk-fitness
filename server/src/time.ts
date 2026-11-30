import { createHash, randomUUID } from 'node:crypto';
import { DateTime } from 'luxon';

/**
 * Days and weeks in the athlete's time zone (TIME_ZONE). Weeks run Monday to Sunday,
 * as on the phone. Dates travel as ISO instants: a scheduled session's `date` is the
 * start of its local day, e.g. 2026-11-30T05:00:00Z in New York.
 */
export class Clock {
  constructor(
    readonly zone: string,
    private nowFn: () => Date = () => new Date(),
  ) {
    if (!DateTime.local().setZone(zone).isValid) throw new Error(`TIME_ZONE "${zone}" is not a valid IANA zone.`);
  }

  now(): DateTime {
    return DateTime.fromJSDate(this.nowFn()).setZone(this.zone);
  }

  /** "2026-11-30" or an ISO instant, as a local day start. */
  day(input?: string): DateTime {
    if (!input) return this.now().startOf('day');
    const parsed = /^\d{4}-\d{2}-\d{2}$/.test(input) ? DateTime.fromISO(input, { zone: this.zone }) : DateTime.fromISO(input).setZone(this.zone);
    if (!parsed.isValid) throw new UserError(`"${input}" is not a date. Use YYYY-MM-DD.`);
    return parsed.startOf('day');
  }

  weekStart(input?: string | DateTime): DateTime {
    const d = typeof input === 'object' ? input : this.day(input);
    return d.startOf('day').minus({ days: d.weekday - 1 });
  }

  /** The instant string the phone stores for a local day. */
  iso(d: DateTime): string {
    return d.toUTC().toISO({ suppressMilliseconds: true })!;
  }

  label(d: DateTime): string {
    return d.toFormat('cccc d LLLL');
  }

  dayKey(d: DateTime): string {
    return d.toFormat('yyyy-LL-dd');
  }

  /** A clock time on a local day: "14:30" on 2026-12-01. */
  at(day: DateTime, hhmm: string): DateTime {
    const m = /^([01]?\d|2[0-3]):([0-5]\d)$/.exec(hhmm);
    if (!m) throw new UserError(`"${hhmm}" is not a time. Use HH:MM, 24 hour.`);
    return day.set({ hour: Number(m[1]), minute: Number(m[2]), second: 0, millisecond: 0 });
  }

  /** An ISO timestamp with or without offset, read in the athlete's zone. */
  instant(input: string): DateTime {
    const d = DateTime.fromISO(input, { zone: this.zone });
    if (!d.isValid) throw new UserError(`"${input}" is not a timestamp. Use ISO 8601, e.g. 2026-12-01T14:30.`);
    return d;
  }
}

/** A mistake in what the caller asked for, shown to them as is. */
export class UserError extends Error {}

/** Upper case, to match Swift's UUID.uuidString. */
export const newId = () => randomUUID().toUpperCase();

/**
 * The id the phone and the server both give the scheduled entry of a template session
 * on a day, so neither creates a duplicate of the other's. Mirrors
 * `Store.scheduledId(planned:day:)` in the app.
 */
export function scheduledId(plannedSessionId: string, dayKey: string): string {
  return stableId(`scheduled|${plannedSessionId.toUpperCase()}|${dayKey}`);
}

/**
 * A UUID derived from a key (SHA-256, shaped as version 5). Mirrors `StableId.named` in
 * ChalkKit; both are checked against shared/vectors/ids.json.
 */
export function stableId(key: string): string {
  const b = createHash('sha256').update(key).digest();
  b[6] = (b[6] & 0x0f) | 0x50;
  b[8] = (b[8] & 0x3f) | 0x80;
  const h = b.subarray(0, 16).toString('hex').toUpperCase();
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20, 32)}`;
}

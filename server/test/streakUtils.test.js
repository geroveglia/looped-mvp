const test = require('node:test');
const assert = require('node:assert');

const {
    getUTCDayDifference,
    checkAndResetStreak,
    updateStreak,
} = require('../utils/streakUtils');

const DAY_MS = 24 * 60 * 60 * 1000;

// Offsets from "now" in whole 24h steps rather than calendar arithmetic:
// setDate() moves local days while getUTCDayDifference counts UTC days, so
// around midnight the two disagree and the test flakes depending on the
// machine's time zone. Subtracting 24h is always exactly one UTC day.
const daysAgo = (n) => new Date(Date.now() - n * DAY_MS);

test('getUTCDayDifference', async (t) => {
    await t.test('is 0 for two times on the same calendar day', () => {
        assert.strictEqual(
            getUTCDayDifference(
                new Date('2026-05-28T10:00:00Z'),
                new Date('2026-05-28T18:00:00Z')
            ),
            0
        );
    });

    await t.test('is 1 across midnight even when only hours apart', () => {
        assert.strictEqual(
            getUTCDayDifference(
                new Date('2026-05-28T22:00:00Z'),
                new Date('2026-05-29T02:00:00Z')
            ),
            1
        );
    });

    await t.test('counts multi-day gaps', () => {
        assert.strictEqual(
            getUTCDayDifference(
                new Date('2026-05-20T12:00:00Z'),
                new Date('2026-05-28T12:00:00Z')
            ),
            8
        );
    });

    await t.test('is negative when the dates are reversed', () => {
        assert.strictEqual(
            getUTCDayDifference(
                new Date('2026-05-28T12:00:00Z'),
                new Date('2026-05-27T12:00:00Z')
            ),
            -1
        );
    });

    await t.test('returns null when either date is missing', () => {
        assert.strictEqual(getUTCDayDifference(null, new Date()), null);
        assert.strictEqual(getUTCDayDifference(new Date(), null), null);
    });

    await t.test('survives a DST boundary (dates are compared in UTC)', () => {
        // Northern-hemisphere spring forward: 2026-03-29 in most of Europe.
        assert.strictEqual(
            getUTCDayDifference(
                new Date('2026-03-28T23:30:00Z'),
                new Date('2026-03-29T23:30:00Z')
            ),
            1
        );
    });
});

test('checkAndResetStreak', async (t) => {
    await t.test('resets the streak after two days of inactivity', () => {
        const user = { streak: 5, last_active_date: daysAgo(2) };
        assert.strictEqual(checkAndResetStreak(user), true);
        assert.strictEqual(user.streak, 0);
    });

    await t.test('leaves a streak alone when the user was active today', () => {
        const user = { streak: 5, last_active_date: new Date() };
        assert.strictEqual(checkAndResetStreak(user), false);
        assert.strictEqual(user.streak, 5);
    });

    await t.test('leaves a streak alone when the user was active yesterday', () => {
        // Yesterday is still alive: the streak only breaks on a full skipped day.
        const user = { streak: 5, last_active_date: daysAgo(1) };
        assert.strictEqual(checkAndResetStreak(user), false);
        assert.strictEqual(user.streak, 5);
    });

    await t.test('zeroes a stale streak on a user who never danced', () => {
        const user = { streak: 3, last_active_date: null };
        assert.strictEqual(checkAndResetStreak(user), true);
        assert.strictEqual(user.streak, 0);
    });

    await t.test('reports no change for a fresh user already at 0', () => {
        const user = { streak: 0, last_active_date: null };
        assert.strictEqual(checkAndResetStreak(user), false);
    });

    await t.test('tolerates a missing user', () => {
        assert.strictEqual(checkAndResetStreak(null), false);
    });
});

test('updateStreak', async (t) => {
    await t.test('starts a new user at 1', () => {
        const user = { streak: 0, last_active_date: null };
        updateStreak(user);
        assert.strictEqual(user.streak, 1);
        assert.ok(user.last_active_date instanceof Date);
    });

    await t.test('increments on a consecutive day', () => {
        const user = { streak: 3, last_active_date: daysAgo(1) };
        updateStreak(user);
        assert.strictEqual(user.streak, 4);
    });

    await t.test('holds steady on a second session the same day', () => {
        const user = { streak: 3, last_active_date: new Date() };
        updateStreak(user);
        assert.strictEqual(user.streak, 3);
    });

    await t.test('restarts at 1 after a broken streak', () => {
        const user = { streak: 9, last_active_date: daysAgo(3) };
        updateStreak(user);
        assert.strictEqual(user.streak, 1);
    });

    await t.test('restarts at 1 if last_active_date is in the future', () => {
        // Clock skew between devices, or a doctored payload.
        const user = { streak: 9, last_active_date: new Date(Date.now() + 3 * DAY_MS) };
        updateStreak(user);
        assert.strictEqual(user.streak, 1);
    });

    await t.test('always stamps last_active_date', () => {
        const user = { streak: 2, last_active_date: daysAgo(1) };
        const before = Date.now();
        updateStreak(user);
        assert.ok(user.last_active_date.getTime() >= before);
    });

    await t.test('tolerates a missing user', () => {
        assert.doesNotThrow(() => updateStreak(null));
    });
});

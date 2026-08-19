const test = require('node:test');
const assert = require('node:assert');

const {
    RANK_THRESHOLDS,
    calculateRank,
    getRankMeta,
    getNextRankInfo,
    checkMonthReset,
    addMonthlyPoints,
} = require('../utils/rankUtils');

/** Minimal stand-in for a mongoose document: just enough surface to save(). */
function fakeUser(fields = {}) {
    return {
        monthly_points: 0,
        rank: 'ghost',
        saved: 0,
        async save() {
            this.saved++;
        },
        ...fields,
    };
}

test('calculateRank', async (t) => {
    await t.test('places a user with no points at ghost', () => {
        assert.strictEqual(calculateRank(0), 'ghost');
    });

    await t.test('promotes exactly at each threshold', () => {
        assert.strictEqual(calculateRank(5000), 'rookie');
        assert.strictEqual(calculateRank(20000), 'pistero');
        assert.strictEqual(calculateRank(100000), 'vip');
    });

    await t.test('holds the rank one point below the next threshold', () => {
        assert.strictEqual(calculateRank(4999), 'ghost');
        assert.strictEqual(calculateRank(19999), 'rookie');
        assert.strictEqual(calculateRank(99999), 'pistero');
    });

    await t.test('never awards immortal on points alone', () => {
        // Immortal is Top-100 based; its threshold is deliberately null.
        assert.strictEqual(calculateRank(50000000), 'vip');
    });

    await t.test('awards immortal when the Top-100 flag is set', () => {
        assert.strictEqual(calculateRank(0, true), 'immortal');
        assert.strictEqual(calculateRank(999999, true), 'immortal');
    });
});

test('getRankMeta', async (t) => {
    await t.test('returns the matching definition', () => {
        const vip = getRankMeta('vip');
        assert.strictEqual(vip.name, 'Dueño del VIP');
        assert.strictEqual(vip.emoji, '👑');
    });

    await t.test('falls back to ghost for an unknown rank', () => {
        assert.strictEqual(getRankMeta('does_not_exist').rank, 'ghost');
    });

    await t.test('covers every rank in RANK_THRESHOLDS', () => {
        for (const { rank } of RANK_THRESHOLDS) {
            assert.strictEqual(getRankMeta(rank).rank, rank);
        }
    });
});

test('getNextRankInfo', async (t) => {
    await t.test('reports the gap to the next rank', () => {
        const info = getNextRankInfo('ghost', 2500);
        assert.strictEqual(info.nextRank, 'rookie');
        assert.strictEqual(info.pointsNeeded, 2500);
        assert.strictEqual(info.progress, 0.5);
    });

    await t.test('clamps progress at 1', () => {
        assert.strictEqual(getNextRankInfo('ghost', 999999).progress, 1.0);
    });

    await t.test('points vip at immortal with no fixed threshold', () => {
        const info = getNextRankInfo('vip', 150000);
        assert.strictEqual(info.nextRank, 'immortal');
        assert.strictEqual(info.pointsNeeded, null);
    });

    await t.test('treats immortal as the ceiling', () => {
        assert.strictEqual(getNextRankInfo('immortal', 999999).nextRank, 'immortal');
    });

    await t.test('does not throw on an unknown rank', () => {
        // Reachable from a stale client or a hand-edited document.
        assert.doesNotThrow(() => getNextRankInfo('bogus', 100));
    });
});

test('checkMonthReset', async (t) => {
    await t.test('stamps the date on first use without resetting', async () => {
        const user = fakeUser({ monthly_points: 4200, monthly_points_updated: null });
        assert.strictEqual(await checkMonthReset(user), false);
        assert.ok(user.monthly_points_updated instanceof Date);
        assert.strictEqual(user.monthly_points, 4200);
    });

    await t.test('does nothing inside the same month', async () => {
        const user = fakeUser({
            monthly_points: 4200,
            monthly_points_updated: new Date(),
        });
        assert.strictEqual(await checkMonthReset(user), false);
        assert.strictEqual(user.monthly_points, 4200);
    });

    await t.test('archives and zeroes when the month rolls over', async () => {
        const lastMonth = new Date();
        lastMonth.setMonth(lastMonth.getMonth() - 1);

        const user = fakeUser({
            monthly_points: 33000,
            rank: 'pistero',
            monthly_points_updated: lastMonth,
        });

        assert.strictEqual(await checkMonthReset(user), true);
        assert.strictEqual(user.monthly_points, 0);
        assert.strictEqual(user.rank, 'ghost');
        assert.strictEqual(user.rank_history.length, 1);
        assert.strictEqual(user.rank_history[0].rank, 'pistero');
        assert.strictEqual(user.rank_history[0].points, 33000);
        assert.strictEqual(user.rank_history[0].badge_earned, false);
    });

    await t.test('gives vip a survivor badge', async () => {
        const lastMonth = new Date();
        lastMonth.setMonth(lastMonth.getMonth() - 1);

        const user = fakeUser({
            monthly_points: 120000,
            rank: 'vip',
            monthly_points_updated: lastMonth,
        });

        await checkMonthReset(user);
        assert.strictEqual(user.badges.length, 1);
        assert.strictEqual(user.badges[0].emoji, '👑');
        assert.strictEqual(user.rank_history[0].badge_earned, true);
        // Only immortals carry a bonus into the next month.
        assert.strictEqual(user.bonus_multiplier, 1.0);
    });

    await t.test('sends immortals to the hall of fame with a bonus', async () => {
        const lastMonth = new Date();
        lastMonth.setMonth(lastMonth.getMonth() - 1);

        const user = fakeUser({
            monthly_points: 500000,
            rank: 'immortal',
            monthly_points_updated: lastMonth,
        });

        await checkMonthReset(user);
        assert.strictEqual(user.hall_of_fame, true);
        assert.strictEqual(user.bonus_multiplier, 1.2);
        assert.strictEqual(user.badges[0].emoji, '⚡');
    });

    await t.test('does not hand out the same survivor badge twice', async () => {
        const lastMonth = new Date();
        lastMonth.setMonth(lastMonth.getMonth() - 1);
        const badgeId = `survivor_${lastMonth.getFullYear()}_${lastMonth.getMonth()}`;

        const user = fakeUser({
            monthly_points: 120000,
            rank: 'vip',
            monthly_points_updated: lastMonth,
            badges: [{ id: badgeId, name: 'ya lo tenía' }],
        });

        await checkMonthReset(user);
        assert.strictEqual(user.badges.length, 1);
        assert.strictEqual(user.rank_history[0].badge_earned, false);
    });
});

test('addMonthlyPoints', async (t) => {
    await t.test('adds points and recalculates the rank', async () => {
        const user = fakeUser({ monthly_points: 4900, monthly_points_updated: new Date() });
        const result = await addMonthlyPoints(null, user, 200);

        assert.strictEqual(result.monthly_points, 5100);
        assert.strictEqual(result.rank, 'rookie');
        assert.strictEqual(user.saved, 1);
    });

    await t.test('applies an ex-immortal bonus multiplier', async () => {
        const user = fakeUser({
            monthly_points: 0,
            bonus_multiplier: 1.2,
            monthly_points_updated: new Date(),
        });
        const result = await addMonthlyPoints(null, user, 1000);

        assert.strictEqual(result.effective_points, 1200);
        assert.strictEqual(result.monthly_points, 1200);
    });

    await t.test('resolves an id through the User model', async () => {
        const user = fakeUser({ monthly_points: 0, monthly_points_updated: new Date() });
        const User = { async findById(id) { return id === 'abc' ? user : null; } };

        const result = await addMonthlyPoints(User, 'abc', 500);
        assert.strictEqual(result.monthly_points, 500);
    });

    await t.test('returns null when the user does not exist', async () => {
        const User = { async findById() { return null; } };
        assert.strictEqual(await addMonthlyPoints(User, 'nope', 500), null);
    });
});

package com.veradroid.home;

/**
 * 方块首页的“卡片大小 / 密度”：0 紧凑、1 标准（和 1.82 之前一样）、2 宽松。
 * 只有数字和选择逻辑，没有任何 Android 类，方便在 JVM 上直接测（tests/home-density-test.sh）。
 * 紧凑要做到：6 寸屏、小字号下首页第一页至少放得下以前的 5 张常见卡片（时钟 / 每日诗词 / 快捷应用 / 最近阅读头部 …）。
 */
final class Density {
    private Density() { }

    static final int COMPACT = 0, STANDARD = 1, LOOSE = 2;
    static final String[] LABELS = { "紧凑", "标准", "宽松" };
    static final String[] HINTS = {
        "卡片更矮、去掉英文小字，首页一屏放得最多",
        "默认大小",
        "卡片更高、间距更大，点按更舒服" };

    static int clamp(int level) { return level < COMPACT ? STANDARD : level > LOOSE ? LOOSE : level; }

    /** 三档里取一个值。 */
    static int pick(int level, int compact, int standard, int loose) {
        switch (clamp(level)) { case COMPACT: return compact; case LOOSE: return loose; default: return standard; }
    }

    static boolean hideCaps(int level) { return clamp(level) == COMPACT; }

    /** 卡片内边距 dp（原来固定 12）。 */
    static int cardPadDp(int level) { return pick(level, 5, 12, 16); }
    /** 卡片之间的空隙 dp（原来固定 10）。 */
    static int gapDp(int level) { return pick(level, 4, 10, 14); }
    /** 时钟卡片大字 sp（原来 52）。 */
    static int clockSp(int level) { return pick(level, 34, 52, 56); }
    /** 每日诗词字号 sp（原来 17）与上下内边距 dp（原来 4）。 */
    static int poemSp(int level) { return pick(level, 15, 17, 18); }
    static int poemPadDp(int level) { return pick(level, 0, 4, 6); }
    /** 快捷应用图标 dp（原来 52）与上边距（原来 6）。 */
    static int quickIconDp(int level) { return pick(level, 38, 52, 58); }
    static int quickTopDp(int level) { return pick(level, 2, 6, 8); }
    /** 继续阅读卡片内边距 dp（原来 10）。 */
    static int continuePadDp(int level) { return pick(level, 5, 10, 12); }
    /** 继续阅读封面宽的上限 dp（原来 130）。 */
    static int coverMaxDp(int level) { return pick(level, 78, 130, 140); }
    /** 最近阅读封面高度上限 = 屏高 / 这个数（原来 4）。 */
    static int recentCoverDiv(int level) { return pick(level, 7, 4, 4); }

    /**
     * 估算：一屏（高度 pageDp）从上往下按卡片高度 heights 排，最多放得下几张（整张放得下才算）。
     * 单位都是 dp；gap 是卡片间距。给测试和“一屏能放几张”的提示用。
     */
    static int fit(int pageDp, int gapDp, int[] heights) {
        int used = 0, n = 0;
        for (int h : heights) {
            int need = h + (n == 0 ? 0 : gapDp);
            if (used + need > pageDp) break;
            used += need;
            n++;
        }
        return n;
    }
}

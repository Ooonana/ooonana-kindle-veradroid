/* Unit tests for tools/vdmemd/vdmemd.c */
#define _GNU_SOURCE
#include <assert.h>
#include <errno.h>
#include <sched.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <unistd.h>

/* Mock state for kill / getpriority / setpriority */
#define MAX_MOCK_TIDS 64
#define MAX_MOCK_SIGS 64

typedef struct {
    pid_t tid;
    int nice_val;
    int set_calls;
    int sched_policy;
    int sched_calls;
    int ioprio;
    int ioprio_calls;
} MockTid;

typedef struct {
    pid_t pid;
    int sig;
} MockSig;

static MockTid g_mock_tids[MAX_MOCK_TIDS];
static int g_mock_tid_count = 0;

static MockSig g_mock_sigs[MAX_MOCK_SIGS];
static int g_mock_sig_count = 0;
static int g_mock_fadvise_count = 0;
static int g_mock_willneed_count = 0;

static void mock_reset(void)
{
    g_mock_tid_count = 0;
    g_mock_sig_count = 0;
    g_mock_fadvise_count = 0;
    g_mock_willneed_count = 0;
}

static int mock_fadvise(int fd)
{
    (void)fd;
    g_mock_fadvise_count++;
    return 0;
}

static int mock_fadvise_willneed(int fd)
{
    (void)fd;
    g_mock_willneed_count++;
    return 0;
}

static MockTid *mock_get_or_add_tid(pid_t tid)
{
    for (int i = 0; i < g_mock_tid_count; i++) {
        if (g_mock_tids[i].tid == tid)
            return &g_mock_tids[i];
    }
    assert(g_mock_tid_count < MAX_MOCK_TIDS);
    MockTid *t = &g_mock_tids[g_mock_tid_count++];
    memset(t, 0, sizeof(*t));
    t->tid = tid;
    t->sched_policy = -1;
    t->ioprio = -1;
    return t;
}

static void mock_set_tid_nice(pid_t tid, int nice_val)
{
    MockTid *t = mock_get_or_add_tid(tid);
    t->nice_val = nice_val;
}

static MockTid *mock_find_tid(pid_t tid)
{
    for (int i = 0; i < g_mock_tid_count; i++) {
        if (g_mock_tids[i].tid == tid)
            return &g_mock_tids[i];
    }
    return NULL;
}

static int mock_kill(pid_t pid, int sig)
{
    if (sig != 0) {
        assert(g_mock_sig_count < MAX_MOCK_SIGS);
        g_mock_sigs[g_mock_sig_count].pid = pid;
        g_mock_sigs[g_mock_sig_count].sig = sig;
        g_mock_sig_count++;
    }
    return 0;
}

static int mock_getpriority(int which, id_t who)
{
    (void)which;
    MockTid *t = mock_find_tid((pid_t)who);
    if (!t) {
        errno = ESRCH;
        return -1;
    }
    errno = 0;
    return t->nice_val;
}

static int mock_setpriority(int which, id_t who, int prio)
{
    (void)which;
    MockTid *t = mock_find_tid((pid_t)who);
    if (!t) {
        errno = ESRCH;
        return -1;
    }
    t->nice_val = prio;
    t->set_calls++;
    return 0;
}

static int count_sig(pid_t pid, int sig)
{
    int c = 0;
    for (int i = 0; i < g_mock_sig_count; i++) {
        if (g_mock_sigs[i].pid == pid && g_mock_sigs[i].sig == sig)
            c++;
    }
    return c;
}

static int mock_sched_setscheduler(pid_t pid, int policy, const struct sched_param *param)
{
    (void)param;
    MockTid *t = mock_get_or_add_tid(pid);
    t->sched_policy = policy;
    t->sched_calls++;
    return 0;
}

static int mock_ioprio_set(int which, int who, int ioprio)
{
    (void)which;
    MockTid *t = mock_get_or_add_tid((pid_t)who);
    t->ioprio = ioprio;
    t->ioprio_calls++;
    return 0;
}

#define VDMEMD_TEST 1
#define vd_kill mock_kill
#define vd_getpriority mock_getpriority
#define vd_setpriority mock_setpriority
#define vd_sched_setscheduler mock_sched_setscheduler
#define vd_ioprio_set mock_ioprio_set
#define vd_fadvise mock_fadvise
#define vd_fadvise_willneed mock_fadvise_willneed
#include "vdmemd.c"

static void write_str(const char *path, const char *content)
{
    FILE *f = fopen(path, "wb");
    assert(f != NULL);
    fputs(content, f);
    fclose(f);
}

static void mkdir_p(const char *path)
{
    char tmp[512];
    snprintf(tmp, sizeof(tmp), "%s", path);
    for (char *p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            mkdir(tmp, 0755);
            *p = '/';
        }
    }
    mkdir(tmp, 0755);
}

static void setup_mock_proc(const char *proc_root, pid_t pid, uid_t uid,
                            const char *pkg, int adj, const char *pidns)
{
    char dir[512], path[640], buf[256];
    snprintf(dir, sizeof(dir), "%s/%d", proc_root, (int)pid);
    mkdir_p(dir);

    snprintf(path, sizeof(path), "%s/status", dir);
    snprintf(buf, sizeof(buf), "Name:\tapp\nUid:\t%u\t%u\t%u\t%u\n",
             (unsigned)uid, (unsigned)uid, (unsigned)uid, (unsigned)uid);
    write_str(path, buf);

    snprintf(path, sizeof(path), "%s/cmdline", dir);
    write_str(path, pkg);

    snprintf(path, sizeof(path), "%s/oom_score_adj", dir);
    snprintf(buf, sizeof(buf), "%d\n", adj);
    write_str(path, buf);

    if (pidns) {
        snprintf(dir, sizeof(dir), "%s/%d/ns", proc_root, (int)pid);
        mkdir_p(dir);
        snprintf(path, sizeof(path), "%s/%d/ns/pid", proc_root, (int)pid);
        unlink(path);
        assert(symlink(pidns, path) == 0);
    }
}

static void setup_mock_thread(const char *proc_root, pid_t pid, pid_t tid,
                              const char *comm, int nice_val)
{
    char dir[512], path[640], buf[128];
    snprintf(dir, sizeof(dir), "%s/%d/task/%d", proc_root, (int)pid, (int)tid);
    mkdir_p(dir);
    snprintf(path, sizeof(path), "%s/comm", dir);
    snprintf(buf, sizeof(buf), "%s\n", comm);
    write_str(path, buf);
    mock_set_tid_nice(tid, nice_val);
}

static void reset_vdmemd_state(const char *work_dir, const char *ctl_dir, const char *proc_root)
{
    g_proc_count = 0;
    g_exclude_count = 0;
    g_stop = 0;
    g_init_pid = 0;
    g_has_pidns = 0;
    g_has_root_id = 0;
    g_core_libs_warmed = 0;
    g_init_pidns[0] = '\0';
    g_freeze_enabled = 1;
    g_parasite_enabled = 1;
    g_last_parasite_kill_ms = 0;
    g_parasite_key_count = 0;
    g_last_fadvise_ms = 0;
    g_last_compact_ms = 0;
    touch_ts_unmap();
    g_touch_ts_path = "";
    g_compact_path = "";
    g_grace_ms = 10000;
    g_emer_mb = 40;
    snprintf(g_work_dir, sizeof(g_work_dir), "%s", work_dir);
    snprintf(g_ctl_dir, sizeof(g_ctl_dir), "%s", ctl_dir);
    g_proc_root = proc_root;
    mock_reset();
}

static void set_file_mtime(const char *path, time_t sec)
{
    struct timeval tv[2];
    tv[0].tv_sec = sec;
    tv[0].tv_usec = 0;
    tv[1].tv_sec = sec;
    tv[1].tv_usec = 0;
    assert(utimes(path, tv) == 0);
}

int main(void)
{
    char base[] = "/tmp/vdmemd_test_XXXXXX";
    assert(mkdtemp(base) != NULL);

    char work_dir[256], ctl_dir[256], proc_dir[256], path[512];
    snprintf(work_dir, sizeof(work_dir), "%s/work", base);
    snprintf(ctl_dir, sizeof(ctl_dir), "%s/ctl", base);
    snprintf(proc_dir, sizeof(proc_dir), "%s/proc", base);
    mkdir_p(work_dir);
    mkdir_p(ctl_dir);
    mkdir_p(proc_dir);

    snprintf(path, sizeof(path), "%s/meminfo", proc_dir);
    write_str(path, "MemTotal:       524288 kB\nMemAvailable:   262144 kB\n");
    snprintf(path, sizeof(path), "%s/vmstat", proc_dir);
    write_str(path, "pgmajfault 100\n");

    /* 1. Fail-closed container boundary test */
    reset_vdmemd_state(work_dir, ctl_dir, proc_dir);
    setup_mock_proc(proc_dir, 1003, 10052, "com.example.cached", 900, "pid:[4026532222]");
    refresh_container_id();
    assert(g_has_pidns == 0 && g_has_root_id == 0);
    assert(pid_in_container(1003) == 0);

    /* Now create container init pid=500 with matching pidns */
    setup_mock_proc(proc_dir, 500, 0, "init", -1000, "pid:[4026532222]");
    snprintf(path, sizeof(path), "%s/pid", work_dir);
    write_str(path, "500\n");
    refresh_container_id();
    assert(g_has_pidns == 1);
    assert(pid_in_container(1003) == 1);

    /* Host process with different pidns must be rejected */
    setup_mock_proc(proc_dir, 1099, 10099, "com.host.app", 900, "pid:[4026531836]");
    assert(pid_in_container(1099) == 0);

    /* 2. Freeze threshold test: adj=200/500 NOT frozen, adj=900 frozen */
    reset_vdmemd_state(work_dir, ctl_dir, proc_dir);
    setup_mock_proc(proc_dir, 1001, 10050, "com.example.audio", 200, "pid:[4026532222]");
    setup_mock_proc(proc_dir, 1002, 10051, "com.example.service", 500, "pid:[4026532222]");
    setup_mock_proc(proc_dir, 1003, 10052, "com.example.cached", 900, "pid:[4026532222]");
    setup_mock_proc(proc_dir, 2001, 10053, "com.example.reader", 0, "pid:[4026532222]");

    /* Threads for fg app 2001 */
    setup_mock_thread(proc_dir, 2001, 2001, "example.reader", 0);
    setup_mock_thread(proc_dir, 2001, 2002, "RenderThread", 0);
    setup_mock_thread(proc_dir, 2001, 2003, "RenderThread", 1);
    setup_mock_thread(proc_dir, 2001, 2004, "HeapTaskDaemon", 10);
    setup_mock_thread(proc_dir, 2001, 2005, "AudioTrack", -16);
    setup_mock_thread(proc_dir, 2001, 2006, "Binder:2001_1", 0);
    setup_mock_thread(proc_dir, 2001, 2007, "RenderThread", -8);

    /* Write $X/fg */
    snprintf(path, sizeof(path), "%s/fg", ctl_dir);
    write_str(path, "com.example.reader\n");

    uint64_t prev_pgmaj = 100;
    int have_pgmaj = 1;
    int64_t last_kill_ms = 0;

    /* Tick 1 at t=1000ms */
    vdmemd_tick(1000, 1, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(count_sig(1001, SIGSTOP) == 0);
    assert(count_sig(1002, SIGSTOP) == 0);
    assert(count_sig(1003, SIGSTOP) == 0);

    /* Check surgical thread nice boost on 2001 */
    assert(mock_find_tid(2001)->nice_val == -5 && mock_find_tid(2001)->set_calls == 1);
    assert(mock_find_tid(2002)->nice_val == -5 && mock_find_tid(2002)->set_calls == 1);
    assert(mock_find_tid(2003)->nice_val == -5 && mock_find_tid(2003)->set_calls == 1);
    assert(mock_find_tid(2004)->nice_val == 10 && mock_find_tid(2004)->set_calls == 0);
    assert(mock_find_tid(2005)->nice_val == -16 && mock_find_tid(2005)->set_calls == 0);
    assert(mock_find_tid(2006)->nice_val == 0 && mock_find_tid(2006)->set_calls == 0);
    assert(mock_find_tid(2007)->nice_val == -8 && mock_find_tid(2007)->set_calls == 0);

    /* Tick 2 at t=12000ms (past 10s grace) */
    vdmemd_tick(12000, 2, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(count_sig(1001, SIGSTOP) == 0); /* adj=200 protected */
    assert(count_sig(1002, SIGSTOP) == 0); /* adj=500 protected */
    assert(count_sig(1003, SIGSTOP) == 1); /* adj=900 frozen */
    assert(count_sig(1099, SIGSTOP) == 0); /* host process untouched */

    /* 3. Switch 2001 to background -> restore ONLY boosted tids to their original nice */
    snprintf(path, sizeof(path), "%s/fg", ctl_dir);
    write_str(path, "com.veradroid.home\n");
    snprintf(path, sizeof(path), "%s/2001/oom_score_adj", proc_dir);
    write_str(path, "700\n");

    vdmemd_tick(13000, 3, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(mock_find_tid(2001)->nice_val == 0);
    assert(mock_find_tid(2002)->nice_val == 0);
    assert(mock_find_tid(2003)->nice_val == 1);  /* restored to original 1, not 0 */
    assert(mock_find_tid(2004)->nice_val == 10 && mock_find_tid(2004)->set_calls == 0);
    assert(mock_find_tid(2005)->nice_val == -16 && mock_find_tid(2005)->set_calls == 0);
    assert(mock_find_tid(2006)->nice_val == 0 && mock_find_tid(2006)->set_calls == 0);
    assert(mock_find_tid(2007)->nice_val == -8 && mock_find_tid(2007)->set_calls == 0);

    /* 4. saver_frozen & idlefz prevent SIGCONT wakeup while Android is frozen */
    snprintf(path, sizeof(path), "%s/fg", ctl_dir);
    write_str(path, "com.example.cached\n"); /* would thaw 1003 if not frozen */

    snprintf(path, sizeof(path), "%s/saver_frozen", work_dir);
    write_str(path, "");
    assert(android_is_frozen() == 1);
    vdmemd_tick(14000, 4, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(count_sig(1003, SIGCONT) == 0);
    unlink(path);

    snprintf(path, sizeof(path), "%s/idlefz", work_dir);
    write_str(path, "");
    assert(android_is_frozen() == 1);
    vdmemd_tick(15000, 5, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(count_sig(1003, SIGCONT) == 0);
    unlink(path);
    assert(android_is_frozen() == 0);

    /* 5. $X/fg vs $W/appprof.pkg freshness test */
    char fg_buf[MAX_PKG_LEN];
    char fg_path[512], ap_path[512];
    snprintf(fg_path, sizeof(fg_path), "%s/fg", ctl_dir);
    snprintf(ap_path, sizeof(ap_path), "%s/appprof.pkg", work_dir);
    write_str(ap_path, "com.old.pkg\n");
    write_str(fg_path, "com.new.fg\n");
    set_file_mtime(ap_path, 1700000000);
    set_file_mtime(fg_path, 1700000010);
    read_fg_pkg(fg_buf, sizeof(fg_buf));
    assert(strcmp(fg_buf, "com.new.fg") == 0);

    write_str(ap_path, "home\n");
    set_file_mtime(ap_path, 1700000020);
    read_fg_pkg(fg_buf, sizeof(fg_buf));
    assert(strcmp(fg_buf, "com.veradroid.home") == 0);

    /* 6. SIGTERM thaws all frozen processes and restores boosted tids */
    /* Re-boost 2001 first */
    snprintf(path, sizeof(path), "%s/2001/oom_score_adj", proc_dir);
    write_str(path, "0\n");
    vdmemd_tick(16000, 6, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(mock_find_tid(2001)->nice_val == -5);
    assert(count_sig(1003, SIGCONT) == 0);

    on_signal(SIGTERM);
    assert(g_stop == 1);
    thaw_all_frozen();
    assert(count_sig(1003, SIGCONT) == 1);
    assert(mock_find_tid(2001)->nice_val == 0);
    assert(mock_find_tid(2002)->nice_val == 0);
    assert(mock_find_tid(2003)->nice_val == 1);
    assert(mock_find_tid(2004)->set_calls == 0);
    assert(mock_find_tid(2005)->set_calls == 0);

    /* 7. Parasite subprocess hunter: strict suffix match + 15s age + adj > 0 + cooldown */
    assert(is_parasite_proc("com.tencent.weread.eink:push") == 1);
    assert(is_parasite_proc("com.tencent.weread.eink:PushCore") == 1);
    assert(is_parasite_proc("com.dragon.read:pushservice") == 1);
    assert(is_parasite_proc("com.dragon.read:channel") == 1);
    assert(is_parasite_proc("com.dragon.read:ad") == 1);
    assert(is_parasite_proc("com.jd.app.reader:beacon") == 1);
    assert(is_parasite_proc("com.jd.app.reader:Bugly") == 1);
    assert(is_parasite_proc("com.jd.app.reader:stat") == 1);
    assert(is_parasite_proc("com.tencent.weread.eink:wns") == 1);
    assert(is_parasite_proc("com.tencent.weread.eink:xg_vip") == 1);
    assert(is_parasite_proc("com.dragon.read:mipush") == 1);
    assert(is_parasite_proc("com.dragon.read:hms") == 1);
    assert(is_parasite_proc("com.dragon.read:tinker") == 1);
    assert(is_parasite_proc("com.dragon.read:report") == 1);
    assert(is_parasite_proc("com.dragon.read:daemon") == 1);
    /* Strictly forbidden targets */
    assert(is_parasite_proc("com.tencent.weread.eink") == 0);
    assert(is_parasite_proc("com.veradroid.home:push") == 0);
    assert(is_parasite_proc("com.veradroid.ime:daemon") == 0);
    assert(is_parasite_proc("com.android.systemui:push") == 0);
    assert(is_parasite_proc("com.tencent.weread.eink:seg") == 0);
    assert(is_parasite_proc("com.tencent.weread.eink:remote") == 0);
    assert(is_parasite_proc("com.tencent.weread.eink:media") == 0);
    assert(is_parasite_proc("com.tencent.weread.eink:player") == 0);
    assert(is_parasite_proc("com.tencent.weread.eink:audio") == 0);
    assert(is_parasite_proc("com.tencent.weread.eink:push_custom") == 0);

    char proc_p[256];
    snprintf(proc_p, sizeof(proc_p), "%s/proc_parasite", base);
    mkdir_p(proc_p);
    snprintf(path, sizeof(path), "%s/meminfo", proc_p);
    write_str(path, "MemTotal:       524288 kB\nMemAvailable:   262144 kB\n");
    snprintf(path, sizeof(path), "%s/vmstat", proc_p);
    write_str(path, "pgmajfault 100\n");

    reset_vdmemd_state(work_dir, ctl_dir, proc_p);
    setup_mock_proc(proc_p, 500, 0, "init", -1000, "pid:[4026532222]");
    setup_mock_proc(proc_p, 3001, 10060, "com.tencent.weread.eink", 0, "pid:[4026532222]");
    setup_mock_proc(proc_p, 3002, 10060, "com.tencent.weread.eink:push", 900, "pid:[4026532222]");
    setup_mock_proc(proc_p, 3003, 10060, "com.tencent.weread.eink:bugly", 900, "pid:[4026532222]");
    setup_mock_proc(proc_p, 3004, 10060, "com.tencent.weread.eink:beacon", 0, "pid:[4026532222]"); /* adj==0 forbidden */
    setup_mock_proc(proc_p, 3005, 10060, "com.tencent.weread.eink:seg", 900, "pid:[4026532222]");
    setup_mock_proc(proc_p, 3006, 10060, "com.tencent.weread.eink:player", 500, "pid:[4026532222]");
    setup_mock_proc(proc_p, 3007, 10001, "com.veradroid.home:push", 900, "pid:[4026532222]");
    setup_mock_proc(proc_p, 3008, 10060, "com.tencent.weread.eink:channel", 200, "pid:[4026532222]"); /* adj 200 = visible / foreground service: a download may run here (audit r108 #8) */

    /* While com.tencent.weread.eink is foreground, its parasite subprocesses must NOT be killed */
    snprintf(path, sizeof(path), "%s/fg", ctl_dir);
    write_str(path, "com.tencent.weread.eink\n");

    /* First seen at t=1000ms -> not old enough */
    vdmemd_tick(1000, 1, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(count_sig(3002, SIGKILL) == 0);
    assert(count_sig(3003, SIGKILL) == 0);

    /* At t=16500ms (age 15.5s >= 15s) -> still protected because fg == com.tencent.weread.eink */
    vdmemd_tick(16500, 2, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(count_sig(3002, SIGKILL) == 0);
    assert(count_sig(3003, SIGKILL) == 0);

    /* Switch foreground away to home -> now bg parasites are hunted with cooldown */
    write_str(path, "com.veradroid.home\n");

    /* At t=17000ms -> one parasite killed, second gated by cooldown */
    vdmemd_tick(17000, 3, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(count_sig(3002, SIGKILL) + count_sig(3003, SIGKILL) == 1);

    /* At t=19500ms (past 2s cooldown) -> second parasite killed */
    vdmemd_tick(19500, 4, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(count_sig(3002, SIGKILL) == 1);
    assert(count_sig(3003, SIGKILL) == 1);
    /* Forbidden targets untouched */
    assert(count_sig(3001, SIGKILL) == 0);
    assert(count_sig(3004, SIGKILL) == 0);
    assert(count_sig(3005, SIGKILL) == 0);
    assert(count_sig(3006, SIGKILL) == 0);
    assert(count_sig(3007, SIGKILL) == 0);
    assert(count_sig(3008, SIGKILL) == 0);
    /* the same subprocess killed PARASITE_MAX_KILLS times is left alone from then on */
    assert(parasite_kills_of("com.tencent.weread.eink:push") == 1);
    parasite_note_kill("com.tencent.weread.eink:push");
    assert(parasite_kills_of("com.tencent.weread.eink:push") >= PARASITE_MAX_KILLS);
    assert(parasite_kills_of("com.dragon.read:ad") == 0);

    /* 8. 256MB (MemTotal < 400MB) single-task exclusive escort */
    char proc_256[256];
    snprintf(proc_256, sizeof(proc_256), "%s/proc_256", base);
    mkdir_p(proc_256);
    snprintf(path, sizeof(path), "%s/meminfo", proc_256);
    write_str(path, "MemTotal:       262144 kB\nMemAvailable:   81920 kB\n");
    snprintf(path, sizeof(path), "%s/vmstat", proc_256);
    write_str(path, "pgmajfault 100\n");

    reset_vdmemd_state(work_dir, ctl_dir, proc_256);
    setup_mock_proc(proc_256, 500, 0, "init", -1000, "pid:[4026532222]");
    setup_mock_proc(proc_256, 4001, 10070, "com.tencent.weread.eink", 0, "pid:[4026532222]");
    setup_mock_proc(proc_256, 4002, 10071, "com.dragon.read", 900, "pid:[4026532222]");
    setup_mock_proc(proc_256, 4003, 10072, "com.example.audio", 200, "pid:[4026532222]");
    setup_mock_proc(proc_256, 4004, 10001, "com.veradroid.home", 900, "pid:[4026532222]");

    /* When fg is home -> do NOT single-task kill */
    snprintf(path, sizeof(path), "%s/fg", ctl_dir);
    write_str(path, "com.veradroid.home\n");
    vdmemd_tick(1000, 1, 256, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(count_sig(4002, SIGKILL) == 0);

    /* When fg is 3rd-party reading app -> SIGKILL cached (adj>=900) 3rd-party bg app immediately */
    write_str(path, "com.tencent.weread.eink\n");
    vdmemd_tick(2000, 2, 256, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(count_sig(4002, SIGKILL) == 1);
    assert(count_sig(4001, SIGKILL) == 0);
    assert(count_sig(4003, SIGKILL) == 0); /* adj=200 protected */
    assert(count_sig(4004, SIGKILL) == 0); /* com.veradroid.home protected */

    /* 9. Cold log page cache eviction (posix_fadvise) with 60s cooldown */
    char log_dir[256];
    snprintf(log_dir, sizeof(log_dir), "%s/logs", base);
    mkdir_p(log_dir);
    snprintf(path, sizeof(path), "%s/boot.log", log_dir);
    write_str(path, "sample log data for fadvise test\n");
    g_fadvise_dir = log_dir;
    g_last_fadvise_ms = 0;
    g_mock_fadvise_count = 0;

    /* 256MB with avail=80MB (>= 50MB) -> no fadvise */
    vdmemd_tick(3000, 3, 256, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(g_mock_fadvise_count == 0);

    /* Drop avail to 40MB (< 50MB) -> triggers fadvise */
    snprintf(path, sizeof(path), "%s/meminfo", proc_256);
    write_str(path, "MemTotal:       262144 kB\nMemAvailable:   40960 kB\n");
    vdmemd_tick(4000, 4, 256, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(g_mock_fadvise_count == 1);

    /* 10s later -> gated by 60s cooldown */
    vdmemd_tick(14000, 5, 256, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(g_mock_fadvise_count == 1);

    /* 61s later -> triggers again */
    vdmemd_tick(65000, 6, 256, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(g_mock_fadvise_count == 2);

    /* 10. SCHED_IDLE + IOPRIO_CLASS_IDLE demotion, fg BE(0) boost, and SIGTERM restore */
    char proc_sched[256];
    snprintf(proc_sched, sizeof(proc_sched), "%s/proc_sched", base);
    mkdir_p(proc_sched);
    snprintf(path, sizeof(path), "%s/meminfo", proc_sched);
    write_str(path, "MemTotal:       524288 kB\nMemAvailable:   262144 kB\n");
    snprintf(path, sizeof(path), "%s/vmstat", proc_sched);
    write_str(path, "pgmajfault 100\n");

    reset_vdmemd_state(work_dir, ctl_dir, proc_sched);
    setup_mock_proc(proc_sched, 500, 0, "init", -1000, "pid:[4026532222]");
    setup_mock_proc(proc_sched, 5001, 10080, "com.example.reader", 0, "pid:[4026532222]");
    setup_mock_thread(proc_sched, 5001, 5001, "example.reader", 0);
    setup_mock_thread(proc_sched, 5001, 5002, "RenderThread", 0);
    setup_mock_proc(proc_sched, 5003, 10081, "com.example.audio", 200, "pid:[4026532222]");
    setup_mock_proc(proc_sched, 5004, 10082, "com.example.bgprev", 900, "pid:[4026532222]");
    setup_mock_proc(proc_sched, 5009, 10084, "com.example.prevapp", 700, "pid:[4026532222]");
    setup_mock_proc(proc_sched, 5005, 10083, "com.example.bgcached", 900, "pid:[4026532222]");
    setup_mock_proc(proc_sched, 5006, 10001, "com.veradroid.home", 900, "pid:[4026532222]");

    snprintf(path, sizeof(path), "%s/fg", ctl_dir);
    write_str(path, "com.example.reader\n");

    vdmemd_tick(1000, 1, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    /* Foreground main + RenderThread get BE(0) ioprio alongside nice -5 */
    assert(mock_find_tid(5001)->nice_val == -5);
    assert(mock_find_tid(5001)->ioprio == IOPRIO_PRIO_VALUE(IOPRIO_CLASS_BE, 0));
    assert(mock_find_tid(5002)->nice_val == -5);
    assert(mock_find_tid(5002)->ioprio == IOPRIO_PRIO_VALUE(IOPRIO_CLASS_BE, 0));
    /* Perceptible audio (adj=200) and whitelisted home (adj=900) are NOT demoted */
    assert(mock_find_tid(5003) == NULL);
    assert(mock_find_tid(5006) == NULL);
    /* adj=700 (previous app / service B) is NOT demoted: system_server calls its binder threads synchronously (audit r108 #9A) */
    assert(mock_find_tid(5009) == NULL);
    /* Cached background 3rd-party (adj=900) demoted to SCHED_IDLE + IOPRIO_CLASS_IDLE */
    assert(mock_find_tid(5004) != NULL);
    assert(mock_find_tid(5004)->sched_policy == SCHED_IDLE);
    assert(mock_find_tid(5004)->ioprio == IOPRIO_PRIO_VALUE(IOPRIO_CLASS_IDLE, 0));
    assert(mock_find_tid(5005) != NULL);
    assert(mock_find_tid(5005)->sched_policy == SCHED_IDLE);
    assert(mock_find_tid(5005)->ioprio == IOPRIO_PRIO_VALUE(IOPRIO_CLASS_IDLE, 0));

    /* Bring 5004 back to foreground -> immediately restored to SCHED_OTHER + boosted to BE(0) */
    write_str(path, "com.example.bgprev\n");
    snprintf(path, sizeof(path), "%s/5004/oom_score_adj", proc_sched);
    write_str(path, "0\n");
    vdmemd_tick(2000, 2, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(mock_find_tid(5004)->sched_policy == SCHED_OTHER);
    assert(mock_find_tid(5004)->nice_val == -5);
    assert(mock_find_tid(5004)->ioprio == IOPRIO_PRIO_VALUE(IOPRIO_CLASS_BE, 0));

    /* Move 5004 to perceptible bg (adj=200) -> restored to nice=0 and BE(4) */
    snprintf(path, sizeof(path), "%s/fg", ctl_dir);
    write_str(path, "com.example.reader\n");
    snprintf(path, sizeof(path), "%s/5004/oom_score_adj", proc_sched);
    write_str(path, "200\n");
    vdmemd_tick(2500, 3, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(mock_find_tid(5004)->sched_policy == SCHED_OTHER);
    assert(mock_find_tid(5004)->nice_val == 0);
    assert(mock_find_tid(5004)->ioprio == IOPRIO_PRIO_VALUE(IOPRIO_CLASS_BE, 4));

    /* 5005 still demoted; SIGTERM/thaw_all_frozen must restore 5005 to SCHED_OTHER + BE(4) */
    assert(mock_find_tid(5005)->sched_policy == SCHED_IDLE);
    thaw_all_frozen();
    assert(mock_find_tid(5005)->sched_policy == SCHED_OTHER);
    assert(mock_find_tid(5005)->ioprio == IOPRIO_PRIO_VALUE(IOPRIO_CLASS_BE, 4));

    /* 11. 600ms touch sprint window suppression + emergency OOM still active */
    char touch_ts_file[256], compact_file[256];
    snprintf(touch_ts_file, sizeof(touch_ts_file), "%s/touch_ts", base);
    snprintf(compact_file, sizeof(compact_file), "%s/compact_memory", base);
    {
        int tfd = open(touch_ts_file, O_RDWR | O_CREAT | O_TRUNC, 0644);
        assert(tfd >= 0);
        uint64_t ts_val = 20000;
        assert(write(tfd, &ts_val, sizeof(ts_val)) == (ssize_t)sizeof(ts_val));
        close(tfd);
    }
    write_str(compact_file, "0\n");

    char proc_sprint[256];
    snprintf(proc_sprint, sizeof(proc_sprint), "%s/proc_sprint", base);
    mkdir_p(proc_sprint);
    snprintf(path, sizeof(path), "%s/meminfo", proc_sprint);
    write_str(path, "MemTotal:       524288 kB\nMemAvailable:   102400 kB\n"); /* 100MB (< 40%) */
    snprintf(path, sizeof(path), "%s/vmstat", proc_sprint);
    write_str(path, "pgmajfault 100\n");

    reset_vdmemd_state(work_dir, ctl_dir, proc_sprint);
    g_touch_ts_path = touch_ts_file;
    g_compact_path = compact_file;
    g_fadvise_dir = log_dir;
    setup_mock_proc(proc_sprint, 500, 0, "init", -1000, "pid:[4026532222]");
    setup_mock_proc(proc_sprint, 6001, 10090, "com.example.reader", 0, "pid:[4026532222]");
    setup_mock_proc(proc_sprint, 6002, 10091, "com.example.bg", 900, "pid:[4026532222]");
    snprintf(path, sizeof(path), "%s/fg", ctl_dir);
    write_str(path, "com.example.reader\n");

    /* Warm up proc table before touch (t=1000ms, touch_ts=20000 so now < touch_ts -> not in sprint) */
    vdmemd_tick(1000, 1, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(g_proc_count == 2);

    /* Now during 600ms sprint window (touch_ts=20000, now=20400 -> delta=400ms < 600ms):
     * drop avail to 50MB (<90MB fadvise thresh), add a new parasite pid 6003,
     * verify bg freeze, parasite scan, fadvise, and compact are all skipped! */
    setup_mock_proc(proc_sprint, 6003, 10091, "com.example.bg:push", 900, "pid:[4026532222]");
    snprintf(path, sizeof(path), "%s/meminfo", proc_sprint);
    write_str(path, "MemTotal:       524288 kB\nMemAvailable:    51200 kB\n");
    g_mock_fadvise_count = 0;
    vdmemd_tick(20400, 2, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(count_sig(6002, SIGSTOP) == 0);   /* bg freeze skipped during sprint */
    assert(g_proc_count == 2);               /* /proc scan skipped during sprint */
    assert(g_mock_fadvise_count == 0);       /* fadvise skipped during sprint */

    /* Emergency OOM deadlock guard MUST STILL WORK during 600ms sprint window! */
    snprintf(path, sizeof(path), "%s/meminfo", proc_sprint);
    write_str(path, "MemTotal:       524288 kB\nMemAvailable:    20480 kB\n"); /* 20MB < 40MB */
    snprintf(path, sizeof(path), "%s/vmstat", proc_sprint);
    write_str(path, "pgmajfault 200\n"); /* delta=100 >= 32 */
    vdmemd_tick(20500, 3, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(count_sig(6002, SIGKILL) == 1);   /* emergency OOM kill fired even in sprint! */
    assert(count_sig(6001, SIGKILL) == 0);   /* foreground protected */

    /* After 600ms sprint expires (now=20700 -> delta=700ms >= 600ms): normal scan & fadvise resume */
    snprintf(path, sizeof(path), "%s/meminfo", proc_sprint);
    write_str(path, "MemTotal:       524288 kB\nMemAvailable:    51200 kB\n");
    vdmemd_tick(20700, 4, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(g_proc_count == 3);               /* /proc scan resumed, saw 6003 */
    assert(g_mock_fadvise_count == 1);       /* fadvise resumed */

    /* 12. Reading-idle async compact_memory gating conditions */
    char cbuf[16];
    /* At t=24000 (idle 4000ms < 5000ms): must NOT compact */
    write_str(compact_file, "0\n");
    g_last_compact_ms = 0;
    vdmemd_tick(24000, 5, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(read_file_buf(compact_file, cbuf, sizeof(cbuf)) > 0 && cbuf[0] == '0');

    /* At t=26000 (idle 6000ms >= 5000ms) but MemAvailable = 250MB (>= 40% of 512MB): must NOT compact */
    snprintf(path, sizeof(path), "%s/meminfo", proc_sprint);
    write_str(path, "MemTotal:       524288 kB\nMemAvailable:   256000 kB\n");
    vdmemd_tick(26000, 6, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(read_file_buf(compact_file, cbuf, sizeof(cbuf)) > 0 && cbuf[0] == '0');

    /* Drop MemAvailable to 150MB (< 40% of 512MB = 204.8MB), but Android frozen -> must NOT compact */
    snprintf(path, sizeof(path), "%s/meminfo", proc_sprint);
    write_str(path, "MemTotal:       524288 kB\nMemAvailable:   153600 kB\n");
    snprintf(path, sizeof(path), "%s/idlefz", work_dir);
    write_str(path, "");
    vdmemd_tick(26500, 7, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(read_file_buf(compact_file, cbuf, sizeof(cbuf)) > 0 && cbuf[0] == '0');
    unlink(path);

    /* Unfrozen + idle >= 5000ms + MemAvailable < 40% -> MUST write "1\n" to compact_memory */
    vdmemd_tick(27000, 8, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(read_file_buf(compact_file, cbuf, sizeof(cbuf)) > 0 && strcmp(cbuf, "1\n") == 0);

    /* 100s later (< 180s cooldown) -> must NOT re-trigger */
    write_str(compact_file, "0\n");
    vdmemd_tick(127000, 9, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(read_file_buf(compact_file, cbuf, sizeof(cbuf)) > 0 && cbuf[0] == '0');

    /* 180s later (>= 180s cooldown) -> MUST re-trigger */
    vdmemd_tick(207000, 10, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(read_file_buf(compact_file, cbuf, sizeof(cbuf)) > 0 && strcmp(cbuf, "1\n") == 0);
    touch_ts_unmap();

    /* 13. Core runtime libraries POSIX_FADV_WILLNEED warm-up:
     * skip on <400MB (256MB devices), warm all 4 core libs once on >=400MB (512MB/1GB devices) */
    char proc_warm[256];
    snprintf(proc_warm, sizeof(proc_warm), "%s/proc_warm", base);
    mkdir_p(proc_warm);
    snprintf(path, sizeof(path), "%s/vmstat", proc_warm);
    write_str(path, "pgmajfault 10\n");
    setup_mock_proc(proc_warm, 500, 0, "init", -1000, "pid:[4026532333]");

    /* Create mock <root>/system/lib core .so files under proc_warm/500/root/system/lib */
    char lib_dir[320];
    snprintf(lib_dir, sizeof(lib_dir), "%s/500/root/system/lib", proc_warm);
    mkdir_p(lib_dir);
    snprintf(path, sizeof(path), "%s/libart.so", lib_dir);
    write_str(path, "ELF_ART");
    snprintf(path, sizeof(path), "%s/libskia.so", lib_dir);
    write_str(path, "ELF_SKIA");
    snprintf(path, sizeof(path), "%s/libhwui.so", lib_dir);
    write_str(path, "ELF_HWUI");
    snprintf(path, sizeof(path), "%s/libandroid_runtime.so", lib_dir);
    write_str(path, "ELF_RUNTIME");

    /* 13a. 256MB device (MemTotal < 400MB): MUST skip warm-up */
    snprintf(path, sizeof(path), "%s/meminfo", proc_warm);
    write_str(path, "MemTotal:       262144 kB\nMemAvailable:   122880 kB\n");
    reset_vdmemd_state(work_dir, ctl_dir, proc_warm);
    vdmemd_tick(1000, 1, 256, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(g_mock_willneed_count == 0);
    assert(g_core_libs_warmed == 1);

    /* 13b. 512MB device (MemTotal >= 400MB): MUST warm all 4 libs exactly once */
    snprintf(path, sizeof(path), "%s/meminfo", proc_warm);
    write_str(path, "MemTotal:       524288 kB\nMemAvailable:   262144 kB\n");
    reset_vdmemd_state(work_dir, ctl_dir, proc_warm);
    vdmemd_tick(1000, 1, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(g_mock_willneed_count == 4);
    assert(g_core_libs_warmed == 1);

    /* Subsequent ticks must NOT re-warm */
    vdmemd_tick(2000, 2, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
    assert(g_mock_willneed_count == 4);

    /* audit r108 #9B: the state letter comes from /proc/<pid>/stat (comm may hold spaces and parentheses) */
    {
        char sp[256];
        snprintf(sp, sizeof(sp), "%s/proc_state", base);
        mkdir_p(sp);
        g_proc_root = sp;
        snprintf(path, sizeof(path), "%s/7001", sp);
        mkdir_p(path);
        snprintf(path, sizeof(path), "%s/7001/stat", sp);
        write_str(path, "7001 (a (b) c) T 1 7001 0 0 -1\n");
        assert(proc_state_char(7001) == 'T');
        write_str(path, "7001 (reader) S 1 7001 0 0 -1\n");
        assert(proc_state_char(7001) == 'S');
        assert(proc_state_char(7002) == 0);
    }

    /* 14. Touch-sprint emergency kill re-verifies live oom_score_adj and container membership */
    {
        char proc_em[256];
        snprintf(proc_em, sizeof(proc_em), "%s/proc_emer", base);
        mkdir_p(proc_em);
        snprintf(path, sizeof(path), "%s/meminfo", proc_em);
        write_str(path, "MemTotal:       524288 kB\nMemAvailable:   262144 kB\n");
        snprintf(path, sizeof(path), "%s/vmstat", proc_em);
        write_str(path, "pgmajfault 100\n");

        reset_vdmemd_state(work_dir, ctl_dir, proc_em);
        prev_pgmaj = 0; have_pgmaj = 0; last_kill_ms = 0;
        setup_mock_proc(proc_em, 500, 0, "init", -1000, "pid:[4026532222]");
        setup_mock_proc(proc_em, 8001, 10090, "com.example.reader", 0, "pid:[4026532222]");
        setup_mock_proc(proc_em, 8002, 10091, "com.example.stale", 900, "pid:[4026532222]");
        setup_mock_proc(proc_em, 8003, 10092, "com.example.recycled", 900, "pid:[4026532222]");
        snprintf(path, sizeof(path), "%s/fg", ctl_dir);
        write_str(path, "com.example.reader\n");

        /* Normal tick populates g_procs with 8002 (adj=900) and 8003 (adj=900) */
        vdmemd_tick(10000, 1, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
        assert(count_sig(8002, SIGKILL) == 0);
        assert(count_sig(8003, SIGKILL) == 0);

        /* Now enter touch sprint (skip /proc scan), drop avail below emergency & spike pgmajfault,
         * but 8002's live adj dropped to 100 and 8003's PID was recycled into host namespace. */
        snprintf(path, sizeof(path), "%s/touch_ts", ctl_dir);
        write_str(path, "10200\n");
        snprintf(path, sizeof(path), "%s/meminfo", proc_em);
        write_str(path, "MemTotal:       524288 kB\nMemAvailable:   20480 kB\n");
        snprintf(path, sizeof(path), "%s/vmstat", proc_em);
        write_str(path, "pgmajfault 500\n");
        snprintf(path, sizeof(path), "%s/8002/oom_score_adj", proc_em);
        write_str(path, "100\n");
        snprintf(path, sizeof(path), "%s/8003/ns/pid", proc_em);
        unlink(path);
        symlink("pid:[4026531836]", path);

        /* Tick 2: best_idx=8002 skipped (live_adj=100 < 500) */
        vdmemd_tick(10300, 2, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
        assert(count_sig(8002, SIGKILL) == 0);
        assert(count_sig(8003, SIGKILL) == 0);

        /* Tick 3: best_idx=8003 skipped (outside container pid ns) */
        snprintf(path, sizeof(path), "%s/vmstat", proc_em);
        write_str(path, "pgmajfault 900\n");
        vdmemd_tick(10400, 3, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
        assert(count_sig(8002, SIGKILL) == 0);
        assert(count_sig(8003, SIGKILL) == 0);

        /* Restore 8002 to adj=900 -> now emergency kill succeeds */
        snprintf(path, sizeof(path), "%s/8002/oom_score_adj", proc_em);
        write_str(path, "900\n");
        snprintf(path, sizeof(path), "%s/touch_ts", ctl_dir);
        write_str(path, "0\n");
        vdmemd_tick(11000, 4, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
        snprintf(path, sizeof(path), "%s/vmstat", proc_em);
        write_str(path, "pgmajfault 1400\n");
        vdmemd_tick(16000, 5, 512, &prev_pgmaj, &have_pgmaj, &last_kill_ms);
        assert(count_sig(8002, SIGKILL) == 1);
    }

    /* Cleanup temp dir */
    char cmd[320];
    snprintf(cmd, sizeof(cmd), "rm -rf %s", base);
    (void)system(cmd);

    printf("vdmemd_test: ALL PASS\n");
    return 0;
}

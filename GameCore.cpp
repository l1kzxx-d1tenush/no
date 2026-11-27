// Game-side logic for Minecraft PE 1.1.5 (iOS arm64, the "fullscreen" IPA).
// All addresses are RVAs (VA - 0x100000000) found by static analysis of that exact binary.
// Nothing is code-patched: we only swap pointers in writable vtables (__DATA), which works
// without jailbreak. Every patch is verified against the expected original pointer first.
#include "GameCore.h"
#include <string.h>
#include <stdio.h>
#include <math.h>
#include <unordered_map>

#ifdef __APPLE__
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach/mach.h>
#endif

// ------------------------------------------------------------------ offsets
static const uintptr_t kVtLocalPlayer  = 0x154c078;  // LocalPlayer vtable (slot 0)
static const uintptr_t kFnLocalAiStep  = 0x436b80;   // LocalPlayer::aiStep, slot 208 (contains the sprint logic)
static const int       kSlotAiStep     = 208;
static const long      kSprintTimerOff = 5652;       // LocalPlayer+0x1614, int32: double-tap sprint window (ticks)
static const long      kHurtTimeOff    = 3668;       // Mob+0xe54, int32 hurtTime (hurtDuration is +4); set to 10 by Mob::handleEntityEvent(HURT)

struct OtherVt { uintptr_t vt, fn; };                // Player-like vtables (similar to LocalPlayer) + their aiStep
static const OtherVt kOtherVts[] = {
    { 0x154cc18, 0x4411ac },
    { 0x158a470, 0xa1b408 },
    { 0x155c748, 0x7cb970 },
};

// ------------------------------------------------------------------ state
static MMConfig gCfg = { false, false, false, 0.3f, 0.3f, 0.3f, 0.3f, 0.3f, 0.3f };
static char     gStatus[160] = "not started";
static int      gAabb = -1, gAabbManual = -1, gCalCand = -1, gCalHits = 0;
static void    *gLocal = nullptr;
static unsigned long gCalls = 0, gLocalSeenAt = 0, gLocalTicks = 0, gOtherTicks = 0;
static int      gHooksOk = 0, gHooksTotal = 0;
static bool     gInstalled = false;

typedef void (*AiStepFn)(void *);
struct Entry { uintptr_t vt; AiStepFn orig; bool local; };
static Entry gEntries[8];
static int   gCount = 0;

struct Box { float base[6]; float out[6]; unsigned long seen; bool valid; };
static std::unordered_map<void *, Box> gBoxes;

MMConfig *MMGetConfig(void) { return &gCfg; }
int  MMAabbOffset(void) { return gAabbManual >= 0 ? gAabbManual : gAabb; }
void MMSetAabbOffset(int off) { gAabbManual = off; if (off < 0) { gAabb = -1; gCalCand = -1; gCalHits = 0; } }

// ------------------------------------------------------------------ AABB helpers
static bool saneBox(const float *f, float minW, float maxW, float minH, float maxH) {
    for (int i = 0; i < 6; i++) if (!(fabsf(f[i]) < 3.0e7f)) return false;   // also rejects NaN
    float dx = f[3] - f[0], dy = f[4] - f[1], dz = f[5] - f[2];
    return dx > minW && dx < maxW && dz > minW && dz < maxW && dy > minH && dy < maxH;
}
// a standing/sneaking player: ~0.6 x ~1.8 x ~0.6
static bool looksLikePlayerBox(const float *f) {
    if (!saneBox(f, 0.5f, 0.7f, 1.4f, 1.95f)) return false;
    return fabsf((f[3] - f[0]) - (f[5] - f[2])) < 0.02f;
}

// ------------------------------------------------------------------ logic (called from the hook)
void MMCore_PreLocal(void *self) {
    // The game starts sprinting when forward >= 0.8 AND (timer > 0 OR sprint key). Keeping the timer
    // positive makes the game's own logic sprint on every forward push (sneak/blind/using item still respected).
    if (gCfg.autoSprint) *(int32_t *)((char *)self + kSprintTimerOff) = 5;
}

void MMCore_PostLocal(void *self) {
    gLocal = self; gLocalSeenAt = gCalls; gLocalTicks++;
    // camera shake is driven by hurtTime: keep it at 0 so bobHurt() never sees a hit
    if (gCfg.noHurtCam) *(int32_t *)((char *)self + kHurtTimeOff) = 0;
    if (gAabbManual >= 0) { gAabb = gAabbManual; return; }
    if (gAabb >= 0) return;
    const char *p = (const char *)self;
    int found = -1;
    for (int o = 0x10; o <= 0x800; o += 4) {
        if (looksLikePlayerBox((const float *)(p + o))) { found = o; break; }
    }
    if (found < 0) { gCalCand = -1; gCalHits = 0; return; }
    if (found == gCalCand) { if (++gCalHits >= 10) gAabb = found; }
    else { gCalCand = found; gCalHits = 1; }
}

static void pruneBoxes() {
    for (auto it = gBoxes.begin(); it != gBoxes.end();) {
        if (gOtherTicks - it->second.seen > 20000) it = gBoxes.erase(it); else ++it;
    }
}

void MMCore_PostOther(void *self) {
    gOtherTicks++;
    int off = MMAabbOffset();
    if (off < 0) return;
    float *a = (float *)((char *)self + off);
    Box &b = gBoxes[self];
    if (!b.valid || memcmp(a, b.out, sizeof b.out) != 0) {
        // first sight, or the game rewrote the box (moved/resized): take it as the new untouched base
        if (!saneBox(a, 0.1f, 2.0f, 0.1f, 3.0f)) { b.valid = false; return; }
        memcpy(b.base, a, sizeof b.base);
        b.valid = true;
    }
    b.seen = gOtherTicks;

    float o[6]; memcpy(o, b.base, sizeof o);
    bool expand = gCfg.hitboxOn;
    if (expand && gLocal && (gCalls - gLocalSeenAt) < 300) {
        // skip our own server-side twin (integrated server) — it sits exactly on the local player
        const float *l = (const float *)((char *)gLocal + off);
        float cx = (b.base[0] + b.base[3]) * 0.5f, cz = (b.base[2] + b.base[5]) * 0.5f;
        float lx = (l[0] + l[3]) * 0.5f,           lz = (l[2] + l[5]) * 0.5f;
        if (fabsf(cx - lx) < 0.35f && fabsf(cz - lz) < 0.35f) expand = false;
    }
    if (expand) {
        o[0] -= gCfg.left;  o[3] += gCfg.right;   // X-  / X+
        o[1] -= gCfg.down;  o[4] += gCfg.up;      // Y-  / Y+
        o[2] -= gCfg.back;  o[5] += gCfg.front;   // Z-  / Z+
    }
    memcpy(a, o, sizeof o);
    memcpy(b.out, o, sizeof o);
    if (gBoxes.size() > 128 && (gOtherTicks & 0x3ff) == 0) pruneBoxes();
}

// ------------------------------------------------------------------ hook + install
static void aiStepHook(void *self) {
    gCalls++;
    uintptr_t vt = *(uintptr_t *)self;
    Entry *e = nullptr;
    for (int i = 0; i < gCount; i++) if (gEntries[i].vt == vt) { e = &gEntries[i]; break; }
    if (!e) return;
    if (e->local) { MMCore_PreLocal(self); e->orig(self); MMCore_PostLocal(self); }
    else          { e->orig(self); MMCore_PostOther(self); }
}

#ifdef __APPLE__
static uintptr_t mainImageBase() {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const struct mach_header_64 *mh = (const struct mach_header_64 *)_dyld_get_image_header(i);
        if (mh && mh->magic == MH_MAGIC_64 && mh->filetype == MH_EXECUTE) return (uintptr_t)mh;
    }
    return 0;
}

static bool patchVtable(uintptr_t base, uintptr_t vtRva, uintptr_t fnRva, bool local) {
    if (gCount >= 8) return false;
    uintptr_t *vt   = (uintptr_t *)(base + vtRva);
    uintptr_t *slot = vt + kSlotAiStep;
    if (vt[-1] != 0 || vt[-2] != 0) return false;        // vtable header (offset-to-top, no RTTI)
    if (*slot != base + fnRva) return false;              // not the binary we analysed -> do nothing
    vm_address_t page = (vm_address_t)slot & ~((vm_address_t)vm_page_size - 1);
    vm_protect(mach_task_self(), page, vm_page_size, FALSE, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
    gEntries[gCount++] = { (uintptr_t)vt, (AiStepFn)(base + fnRva), local };
    *slot = (uintptr_t)&aiStepHook;
    return true;
}
#endif

bool MMInstallGameHooks(void) {
    if (gInstalled) return gHooksOk > 0;
    gInstalled = true;
#ifdef __APPLE__
    uintptr_t base = mainImageBase();
    if (!base) { snprintf(gStatus, sizeof gStatus, "no main image"); return false; }
    gHooksTotal = 1 + (int)(sizeof(kOtherVts) / sizeof(kOtherVts[0]));
    if (patchVtable(base, kVtLocalPlayer, kFnLocalAiStep, true)) gHooksOk++;
    for (size_t i = 0; i < sizeof(kOtherVts) / sizeof(kOtherVts[0]); i++)
        if (patchVtable(base, kOtherVts[i].vt, kOtherVts[i].fn, false)) gHooksOk++;
    return gHooksOk > 0;
#else
    return false;
#endif
}

const char *MMStatusText(void) {
    char aabb[24];
    int off = MMAabbOffset();
    if (off >= 0) snprintf(aabb, sizeof aabb, "0x%x", off); else snprintf(aabb, sizeof aabb, "scan...");
    snprintf(gStatus, sizeof gStatus, "hooks %d/%d | ticks L%lu O%lu | aabb %s",
             gHooksOk, gHooksTotal, gLocalTicks, gOtherTicks, aabb);
    return gStatus;
}

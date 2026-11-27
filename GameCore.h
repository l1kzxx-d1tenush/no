#pragma once
#include <stdint.h>
#include <stdbool.h>
#ifdef __cplusplus
extern "C" {
#endif

typedef struct MMConfig {
    bool  autoSprint;
    bool  hitboxOn;
    bool  noHurtCam;                            // no camera shake when hit
    float up, down, left, right, front, back;   // blocks added to each side of other players' box
} MMConfig;

MMConfig   *MMGetConfig(void);
bool        MMInstallGameHooks(void);   // true when the LocalPlayer hook is in
const char *MMStatusText(void);         // one-line status for the menu footer
int         MMAabbOffset(void);         // -1 until found
void        MMSetAabbOffset(int off);   // manual override, -1 = auto

// exposed for the host-side test
void MMCore_PreLocal(void *self);
void MMCore_PostLocal(void *self);
void MMCore_PostOther(void *self);

#ifdef __cplusplus
}
#endif

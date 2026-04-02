#ifndef Aimbot_h
#define Aimbot_h

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <mach/mach.h>

typedef NS_ENUM(NSInteger, AimbotHitboxType) {
    AimbotHitbox_Head   = 0,
    AimbotHitbox_Neck   = 1,
    AimbotHitbox_Chest  = 2,
    AimbotHitbox_Body   = 3,
};

struct AimbotSettings {
    bool enabled;
    float fov;
    bool fovCheck;
    bool drawFov;
    float smooth;
    int hitboxType;
    bool visibleCheck;
    bool enableDebugLog;

    // ── Auto Fire ──
    bool  autoFire;             // стрелять автоматически когда навёлся
    float autoFireThreshold;    // порог (px на экране). 0 = авто (10px)
    int   autoFireDelayMs;      // пауза между очередями. 0 = без паузы
};

// Результат работы аимбота за кадр
struct AimbotResult {
    bool  aimed;         // true = цель найдена, наводимся
    bool  onTarget;      // true = прицел уже достаточно близко к цели
    bool  fired;         // true = автострельба сработала в этом кадре
    float screenDist;    // расстояние прицела до цели на экране (px)
};

AimbotResult Aimbot_Update(const AimbotSettings& settings,
                           mach_vm_address_t localPlayer,
                           mach_vm_address_t playersDictAddr,
                           uint8_t localTeam,
                           task_t task,
                           mach_vm_address_t camera,
                           CGFloat w2sW,
                           CGFloat w2sH,
                           bool *outTargetVisible);

void Aimbot_DrawFOV(CGFloat centerX, CGFloat centerY, CGFloat radius,
                    NSMutableArray *outSegments);

void Aimbot_Reset(void);

#endif
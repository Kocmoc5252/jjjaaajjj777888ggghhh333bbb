//
//  ESPRain.mm
//  Дождь в мировых координатах: случайные точки вокруг игрока на карте,
//  падение по Y, WorldToScreen → экран.
//

#import "ESPRain.h"
#import "esp.h"
#import "ESPPlayerPosition.h"
#import "../unity_api/unity.h"
#import "../helpers/Vector3.h"
#import <vector>
#import <cstdlib>
#include <math.h>

#pragma mark - Constants

static const int kRainDropCount = 50;  // Уменьшено с 100 до 50
static const float kFallSpeed = 2.5f;  // Уменьшено с 4.0 до 2.5 (еще плавнее)
static const float kMinLength = 4.0f;  // Уменьшено с 8.0 до 4.0
static const float kMaxLength = 15.0f;  // Уменьшено с 20.0 до 15.0
static const float kSpawnRadiusXZ = 40.0f;  // Увеличено с 25.0 до 40.0 (шире)
static const float kSpawnHeightMin = 8.0f;
static const float kSpawnHeightMax = 30.0f;
static const float kWobbleSpeed = 0.0f;  // Убрано вращение (было 0.5)
static const float kWobbleAmount = 0.0f;  // Убрано вращение (было 0.1)

#pragma mark - Particle (world space)

struct RainDrop {
    Vector3 pos;
    float speed;
    float length;
    float wobblePhase;
    float wobbleDir;
};

#pragma mark - Storage

static std::vector<RainDrop> g_rainDrops;
static BOOL g_rainEnabled = YES;
static BOOL g_rainGlowEnabled = NO;  // Новое: стиль дождя (default/glow)

static float frand(void) { return (float)arc4random() / (float)UINT32_MAX; }
static float frandRange(float a, float b) { return a + frand() * (b - a); }

#pragma mark - Implementation

static void respawnDrop(RainDrop &drop, const Vector3 &playerPos)
{
    drop.pos.x = playerPos.x + frandRange(-kSpawnRadiusXZ, kSpawnRadiusXZ);
    drop.pos.y = playerPos.y + frandRange(kSpawnHeightMin, kSpawnHeightMax);
    drop.pos.z = playerPos.z + frandRange(-kSpawnRadiusXZ, kSpawnRadiusXZ);
    drop.speed = kFallSpeed * (0.8f + frand() * 0.4f);
    drop.length = kMinLength + frand() * (kMaxLength - kMinLength);
    drop.wobblePhase = frand() * 6.28318531f;
    drop.wobbleDir = (frand() > 0.5f) ? 1.0f : -1.0f;
}

void ESPRain_Update(mach_vm_address_t localPlayer, mach_vm_address_t camera, task_t task,
                    CGFloat w2sW, CGFloat w2sH, float deltaTime)
{
    if (!g_rainEnabled || !localPlayer || !camera || !task || w2sW < 10.0f || w2sH < 10.0f)
        return;

    Vector3 playerPos = {0, 0, 0};
    if (!ESPPlayerPosition_Get(localPlayer, task, &playerPos))
        return;

    if (g_rainDrops.empty()) {
        g_rainDrops.reserve(kRainDropCount);
        for (int i = 0; i < kRainDropCount; i++) {
            RainDrop drop;
            respawnDrop(drop, playerPos);
            drop.pos.y = playerPos.y + frandRange(-2.0f, kSpawnHeightMax);
            g_rainDrops.push_back(drop);
        }
    }

    for (auto &drop : g_rainDrops) {
        drop.pos.y -= drop.speed * deltaTime;
        // Убрано вращение - капли падают прямо вниз

        bool respawn = (drop.pos.y < playerPos.y - 5.0f);

        if (!respawn) {
            Vector3 screen = WorldToScreen(drop.pos, camera, w2sW, w2sH, task);
            if (screen.z < 0.9f)
                respawn = true;
        }

        if (respawn)
            respawnDrop(drop, playerPos);
    }
}

void ESPRain_Render(mach_vm_address_t camera, task_t task, CGFloat w2sW, CGFloat w2sH,
                    NSMutableArray *outSegments)
{
    if (!g_rainEnabled || !camera || !task || !outSegments || g_rainDrops.empty()) return;

    for (const auto &drop : g_rainDrops) {
        Vector3 tip = drop.pos;
        Vector3 tail = tip;
        tail.y += drop.length;

        Vector3 screenTip = WorldToScreen(tip, camera, w2sW, w2sH, task);
        Vector3 screenTail = WorldToScreen(tail, camera, w2sW, w2sH, task);

        if (screenTip.z < 0.9f || screenTail.z < 0.9f) continue;

        ESPSkeletonSegment seg = {
            CGPointMake((CGFloat)screenTip.x, (CGFloat)screenTip.y),
            CGPointMake((CGFloat)screenTail.x, (CGFloat)screenTail.y)
        };
        [outSegments addObject:[NSValue valueWithBytes:&seg objCType:@encode(ESPSkeletonSegment)]];
    }
}

void ESPRain_Clear(void)
{
    g_rainDrops.clear();
}

void ESPRain_SetEnabled(BOOL enabled)
{
    g_rainEnabled = enabled;
}

BOOL ESPRain_IsEnabled(void)
{
    return g_rainEnabled;
}

void ESPRain_SetGlowEnabled(BOOL enabled)
{
    g_rainGlowEnabled = enabled;
}

BOOL ESPRain_IsGlowEnabled(void)
{
    return g_rainGlowEnabled;
}

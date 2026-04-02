#import "Aimbot.h"
#import "../drawing_view/esp.h"
#import "../unity_api/unity.h"
#import "../helpers/Vector3.h"
#import <math.h>
#import <QuartzCore/QuartzCore.h>

#pragma mark - Offsets

static const uint32_t kCameraHolderOffset    = 0x28;
static const uint32_t kCharacterViewOffset   = 0x48;
static const uint32_t kAimControllerOffset   = 0x80;
static const uint32_t kWeaponryCtrlOffset    = 0x88;
static const uint32_t kOcclusionCtrlOffset   = 0xB0;
static const uint32_t kBipedmapInView        = 0x48;

static const uint32_t kAimingDataOffset      = 0x90;

static const uint32_t kViewPitch  = 0x18;
static const uint32_t kViewYaw    = 0x1C;
static const uint32_t kShotPitch  = 0x24;
static const uint32_t kShotYaw    = 0x28;

static const uint32_t kWeaponCtrlInWC     = 0xA0;
static const uint32_t kWeaponParamsOffset = 0xA8;
static const uint32_t kWeaponIDOffset     = 0x18;

static const uint32_t kHeadBoneOffset = 0x20;

static const uint32_t kVisibilityState = 0x34;
static const uint32_t kOcclusionState  = 0x38;

// ── GunController (для автострельбы) ──
static const uint32_t kGunCtrlInWC  = 0xA0;
static const uint32_t kShootState   = 0x140;   // int: 2=Stopped, 3=LoopShooting
static const uint32_t kShootFlag1   = 0x218;   // bool
static const uint32_t kShootFlag2   = 0x244;   // bool

#pragma mark - State

static int   s_prevWeaponID = 0;
static float s_prevPitch    = 0.0f;
static float s_prevYaw      = 0.0f;

// ── Auto-fire state ──
static bool   s_firing       = false;
static double s_fireStart    = 0.0;
static double s_fireStop     = 0.0;
static double s_lastWrite    = 0.0;
static int    s_onTargetFrames = 0;   // сколько кадров подряд onTarget
static int    s_offTargetFrames = 0;  // сколько кадров подряд offTarget

void Aimbot_Reset(void)
{
    s_prevWeaponID  = 0;
    s_prevPitch     = 0.0f;
    s_prevYaw       = 0.0f;
    s_firing        = false;
    s_fireStart     = 0.0;
    s_fireStop      = 0.0;
    s_lastWrite     = 0.0;
    s_onTargetFrames  = 0;
    s_offTargetFrames = 0;
}

#pragma mark - Math helpers

static inline float NormAngle(float a)
{
    a = fmodf(a + 180.0f, 360.0f);
    if (a < 0.0f) a += 360.0f;
    return a - 180.0f;
}

static inline float Clampf(float v, float lo, float hi)
{
    return v < lo ? lo : (v > hi ? hi : v);
}

static inline float SmoothToFactor(float smooth)
{
    if (smooth < 0.01f) return 1.0f;
    return 1.0f / (1.0f + smooth);
}

#pragma mark - Readers

static Vector3 ReadBonePos(mach_vm_address_t bipedMap, uint32_t offset, task_t task)
{
    if (!bipedMap) return Vector3(0, 0, 0);

    mach_vm_address_t bone = Read<mach_vm_address_t>(bipedMap + offset, task);
    if (!bone) return Vector3(0, 0, 0);

    Vector3 pos = get_position_by_transform(bone, task);

    if (pos.x == 0.0f && pos.y == 0.0f && pos.z == 0.0f) {
        mach_vm_address_t ptr = Read<mach_vm_address_t>(bone + 0xB0, task);
        if (ptr) pos = Read<Vector3>(ptr + 0x44, task);
    }

    return pos;
}

static bool IsVisible(mach_vm_address_t player, task_t task)
{
    mach_vm_address_t occ = Read<mach_vm_address_t>(player + kOcclusionCtrlOffset, task);
    if (!occ) return true;

    int vis  = Read<int>(occ + kVisibilityState, task);
    int occl = Read<int>(occ + kOcclusionState,  task);

    return (vis == 2 && occl != 1);
}

static int ReadWeaponID(mach_vm_address_t localPlayer, task_t task)
{
    mach_vm_address_t wc = Read<mach_vm_address_t>(localPlayer + kWeaponryCtrlOffset, task);
    if (!wc) return 0;

    mach_vm_address_t ctrl = Read<mach_vm_address_t>(wc + kWeaponCtrlInWC, task);
    if (!ctrl) return 0;

    mach_vm_address_t params = Read<mach_vm_address_t>(ctrl + kWeaponParamsOffset, task);
    if (!params) return 0;

    return Read<int>(params + kWeaponIDOffset, task);
}

#pragma mark - GunController (Auto-Fire)

static mach_vm_address_t GetGunCtrl(mach_vm_address_t localPlayer, task_t task)
{
    if (!localPlayer) return 0;

    mach_vm_address_t wc = Read<mach_vm_address_t>(localPlayer + kWeaponryCtrlOffset, task);
    if (!wc) return 0;

    mach_vm_address_t gc = Read<mach_vm_address_t>(wc + kGunCtrlInWC, task);
    if (!gc || gc < 0x100000) return 0;

    return gc;
}

// Принудительная запись в GunController
static void ForceGun(mach_vm_address_t gc, bool fire, task_t task)
{
    if (fire) {
        Write<int> (gc + kShootState,  3, task);   // LoopShooting
        Write<bool>(gc + kShootFlag1, true,  task);
        Write<bool>(gc + kShootFlag2, true,  task);
    } else {
        Write<int> (gc + kShootState,  2, task);   // Stopped
        Write<bool>(gc + kShootFlag1, false, task);
        Write<bool>(gc + kShootFlag2, false, task);
    }
    s_lastWrite = CACurrentMediaTime();
}

// Стабильное управление стрельбой с гистерезисом по кадрам
static void SetFiring(mach_vm_address_t gc, bool wantFire, task_t task)
{
    double now = CACurrentMediaTime();

    if (wantFire) {
        s_onTargetFrames++;
        s_offTargetFrames = 0;
    } else {
        s_offTargetFrames++;
        // НЕ обнуляем onTargetFrames сразу — hold
    }

    if (!s_firing) {
        // ── Не стреляем → начать? ──
        // Нужно 2+ кадра подряд onTarget чтобы начать (анти-дёрганье)
        if (s_onTargetFrames >= 2) {
            ForceGun(gc, true, task);
            s_firing    = true;
            s_fireStart = now;
        }
    } else {
        // ── Стреляем → остановить? ──
        double firingMs = (now - s_fireStart) * 1000.0;

        // Hold-time: не останавливаем раньше 100ms
        // + нужно 3 кадра offTarget подряд чтобы остановить
        if (s_offTargetFrames >= 3 && firingMs >= 100.0) {
            ForceGun(gc, false, task);
            s_firing   = false;
            s_fireStop = now;
            s_onTargetFrames = 0;
        } else {
            // Продолжаем стрелять — подтверждаем каждые 50ms
            if (now - s_lastWrite >= 0.05) {
                ForceGun(gc, true, task);
            }
        }
    }
}

// Принудительный стоп стрельбы
static void StopFiring(mach_vm_address_t localPlayer, task_t task)
{
    if (!s_firing) return;
    mach_vm_address_t gc = GetGunCtrl(localPlayer, task);
    if (gc) ForceGun(gc, false, task);
    s_firing          = false;
    s_fireStop        = CACurrentMediaTime();
    s_onTargetFrames  = 0;
    s_offTargetFrames = 0;
}

#pragma mark - FOV Drawing

void Aimbot_DrawFOV(CGFloat cx, CGFloat cy, CGFloat r, NSMutableArray *out)
{
    if (!out || r <= 0) return;

    const int N = 64;
    for (int i = 0; i < N; i++) {
        float a1 = (float)i       / (float)N * 2.0f * M_PI;
        float a2 = (float)(i + 1) / (float)N * 2.0f * M_PI;

        ESPSkeletonSegment seg = {
            CGPointMake(cx + cosf(a1) * r, cy + sinf(a1) * r),
            CGPointMake(cx + cosf(a2) * r, cy + sinf(a2) * r)
        };

        [out addObject:[NSValue valueWithBytes:&seg objCType:@encode(ESPSkeletonSegment)]];
    }
}

#pragma mark - Main

AimbotResult Aimbot_Update(const AimbotSettings& settings,
                           mach_vm_address_t localPlayer,
                           mach_vm_address_t playersDictAddr,
                           uint8_t localTeam,
                           task_t task,
                           mach_vm_address_t camera,
                           CGFloat w2sW, CGFloat w2sH,
                           bool *outTargetVisible)
{
    AimbotResult result = { false, false, false, 99999.0f };

    if (outTargetVisible) *outTargetVisible = false;

    // ── Выключен или невалидные данные ──
    if (!settings.enabled) {
        StopFiring(localPlayer, task);
        return result;
    }
    if (!localPlayer || !playersDictAddr || !task || !camera) {
        StopFiring(localPlayer, task);
        return result;
    }

    mach_vm_address_t aimCtrl = Read<mach_vm_address_t>(localPlayer + kAimControllerOffset, task);
    if (!aimCtrl) return result;

    mach_vm_address_t aimData = Read<mach_vm_address_t>(aimCtrl + kAimingDataOffset, task);
    if (!aimData) return result;

    float curPitch = Read<float>(aimData + kViewPitch, task);
    float curYaw   = Read<float>(aimData + kViewYaw,   task);

    int weaponID = ReadWeaponID(localPlayer, task);
    if (weaponID != s_prevWeaponID) {
        s_prevWeaponID = weaponID;
        s_prevPitch = curPitch;
        s_prevYaw   = curYaw;
        StopFiring(localPlayer, task);
        return result;
    }

    float dpCheck = fabsf(curPitch - s_prevPitch);
    float dyCheck = fabsf(NormAngle(curYaw - s_prevYaw));
    if (dpCheck > 30.0f || dyCheck > 30.0f) {
        s_prevPitch = curPitch;
        s_prevYaw   = curYaw;
        return result;
    }

    // ── Позиция камеры ──
    mach_vm_address_t camHolder = Read<mach_vm_address_t>(localPlayer + kCameraHolderOffset, task);
    Vector3 camPos(0, 0, 0);
    if (camHolder) {
        camPos = get_position_by_transform(camHolder, task);
    }
    if (camPos.x == 0.0f && camPos.y == 0.0f && camPos.z == 0.0f) {
        mach_vm_address_t view = Read<mach_vm_address_t>(localPlayer + kCharacterViewOffset, task);
        if (view) {
            mach_vm_address_t bm = Read<mach_vm_address_t>(view + kBipedmapInView, task);
            if (bm) camPos = ReadBonePos(bm, kHeadBoneOffset, task);
        }
    }
    if (camPos.x == 0.0f && camPos.y == 0.0f && camPos.z == 0.0f) return result;

    // ── Поиск ближайшего врага в FOV ──
    using Dict = Dictionary<int, mach_vm_address_t>;
    Dict dict(task, (uintptr_t)playersDictAddr);
    int count = dict.get_Count();
    if (count <= 0) return result;

    auto vals = dict.get_Values();

    float bestDist = 99999.0f;
    Vector3 bestPos(0, 0, 0);
    bool found = false;
    bool targetVisible = false;

    float cx = (float)w2sW * 0.5f;
    float cy = (float)w2sH * 0.5f;

    uint32_t boneOff = kHeadBoneOffset;
    switch (settings.hitboxType) {
        case 0: boneOff = 0x20; break;
        case 1: boneOff = 0x28; break;
        case 2: boneOff = 0x30; break;
        case 3: boneOff = 0x88; break;
    }

    for (int i = 0; i < count; i++) {
        mach_vm_address_t p = vals[i];

        if (Read<uint8_t>(p + 0x79, task) == localTeam) continue;

        mach_vm_address_t view = Read<mach_vm_address_t>(p + kCharacterViewOffset, task);
        if (!view) continue;

        mach_vm_address_t bm = Read<mach_vm_address_t>(view + kBipedmapInView, task);
        if (!bm) continue;

        bool isVisible = IsVisible(p, task);
        if (settings.visibleCheck && !isVisible) continue;

        Vector3 headPos = ReadBonePos(bm, boneOff, task);
        if (headPos.x == 0.0f && headPos.y == 0.0f && headPos.z == 0.0f) continue;

        Vector3 scr = WorldToScreen(headPos, camera, w2sW, w2sH, task);
        if (scr.z < 0.9f) continue;

        float dx = scr.x - cx;
        float dy = scr.y - cy;
        float dist = sqrtf(dx * dx + dy * dy);

        if (settings.fovCheck && dist > settings.fov) continue;

        if (dist < bestDist) {
            bestDist      = dist;
            bestPos       = headPos;
            found         = true;
            targetVisible = isVisible;
        }
    }

    // ── Нет цели ──
    if (!found) {
        s_prevWeaponID = weaponID;
        s_prevPitch    = curPitch;
        s_prevYaw      = curYaw;

        // Автострельба: нет цели → стоп
        if (settings.autoFire) {
            mach_vm_address_t gc = GetGunCtrl(localPlayer, task);
            if (gc) SetFiring(gc, false, task);
        }
        return result;
    }

    // ── Наводка ──
    float dirX = bestPos.x - camPos.x;
    float dirY = bestPos.y - camPos.y;
    float dirZ = bestPos.z - camPos.z;

    float dist3d = sqrtf(dirX * dirX + dirY * dirY + dirZ * dirZ);
    if (dist3d < 0.001f) return result;

    float tgtPitch = -asinf(Clampf(dirY / dist3d, -1.0f, 1.0f)) * (180.0f / (float)M_PI);
    float tgtYaw   =  atan2f(dirX, dirZ) * (180.0f / (float)M_PI);

    float factor = SmoothToFactor(settings.smooth);

    float dP = tgtPitch - curPitch;
    float dY = NormAngle(tgtYaw - curYaw);

    float newPitch = curPitch + dP * factor;
    float newYaw   = curYaw   + dY * factor;

    newPitch = Clampf(newPitch, -89.0f, 89.0f);

    Write<float>(aimData + kViewPitch, newPitch, task);
    Write<float>(aimData + kViewYaw,   newYaw,   task);
    Write<float>(aimData + kShotPitch, newPitch, task);
    Write<float>(aimData + kShotYaw,   newYaw,   task);

    s_prevPitch    = newPitch;
    s_prevYaw      = newYaw;
    s_prevWeaponID = weaponID;

    if (outTargetVisible) *outTargetVisible = targetVisible;

    // ── Результат ──
    result.aimed      = true;
    result.screenDist = bestDist;

    // Порог onTarget: экранное расстояние после наводки
    float threshold = settings.autoFireThreshold;
    if (threshold < 0.5f) threshold = 10.0f;   // default 10px

    // Проверяем остаточный угол (после записи)
    float remainP = fabsf(tgtPitch - newPitch);
    float remainY = fabsf(NormAngle(tgtYaw - newYaw));

    // onTarget если:
    //  - экранное расстояние < threshold  ИЛИ
    //  - остаточный угол < 2° (прицел почти на цели)
    bool onTarget = (bestDist < threshold) || (remainP < 2.0f && remainY < 2.0f);
    result.onTarget = onTarget;

    // ── Auto Fire ──
    if (settings.autoFire) {
        mach_vm_address_t gc = GetGunCtrl(localPlayer, task);
        if (gc) {
            // Cooldown между очередями
            bool cooldownOk = true;
            if (settings.autoFireDelayMs > 0 && !s_firing && s_fireStop > 0) {
                double ms = (CACurrentMediaTime() - s_fireStop) * 1000.0;
                if (ms < (double)settings.autoFireDelayMs) cooldownOk = false;
            }

            if (cooldownOk) {
                // SetFiring сам решает: начать/продолжить/остановить
                // с гистерезисом по кадрам и hold-time
                SetFiring(gc, onTarget, task);
                result.fired = s_firing;
            }
        }
    }

    return result;
}
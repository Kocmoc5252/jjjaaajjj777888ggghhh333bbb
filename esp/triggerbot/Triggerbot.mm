//
//  Triggerbot.mm
//  Стабильный триггербот v2 с гистерезисом
//

#import "Triggerbot.h"
#import "../drawing_view/esp.h"
#import "../unity_api/unity.h"
#import "../helpers/Vector3.h"
#import <math.h>
#import <QuartzCore/QuartzCore.h>

#pragma mark - Offsets

static const uint32_t kCharView     = 0x48;
static const uint32_t kBipedmapIn   = 0x48;
static const uint32_t kWeaponryCtrl = 0x88;
static const uint32_t kGunCtrlIn    = 0xA0;
static const uint32_t kOcclCtrl     = 0xB0;

static const uint32_t kShootState   = 0x140;
static const uint32_t kShootFlag1   = 0x218;
static const uint32_t kShootFlag2   = 0x244;

static const uint32_t kBoneHead     = 0x20;
static const uint32_t kBoneNeck     = 0x28;
static const uint32_t kBoneSpine1   = 0x38;
static const uint32_t kBoneHip      = 0x88;

static const uint32_t kVisState     = 0x34;
static const uint32_t kOcclState    = 0x38;

#pragma mark - State

static bool   s_firing       = false;
static double s_fireStart    = 0.0;
static double s_fireStop     = 0.0;
static double s_lastWrite    = 0.0;
static int    s_framesIn     = 0;   // кадров подряд враг в FOV
static int    s_framesOut    = 0;   // кадров подряд вне FOV

#pragma mark - Helpers

static Vector3 ReadBone(mach_vm_address_t bm, uint32_t off, task_t task)
{
    if (!bm) return Vector3(0, 0, 0);
    mach_vm_address_t bone = Read<mach_vm_address_t>(bm + off, task);
    if (!bone) return Vector3(0, 0, 0);
    Vector3 pos = get_position_by_transform(bone, task);
    if (pos.x == 0.0f && pos.y == 0.0f && pos.z == 0.0f) {
        mach_vm_address_t ptr = Read<mach_vm_address_t>(bone + 0xB0, task);
        if (ptr) pos = Read<Vector3>(ptr + 0x44, task);
    }
    return pos;
}

static bool IsVisible(mach_vm_address_t p, task_t task)
{
    mach_vm_address_t occ = Read<mach_vm_address_t>(p + kOcclCtrl, task);
    if (!occ) return true;
    return (Read<int>(occ + kVisState, task) == 2 &&
            Read<int>(occ + kOcclState, task) != 1);
}

static mach_vm_address_t GetGunCtrl(mach_vm_address_t lp, task_t task)
{
    if (!lp) return 0;
    mach_vm_address_t wc = Read<mach_vm_address_t>(lp + kWeaponryCtrl, task);
    if (!wc) return 0;
    mach_vm_address_t gc = Read<mach_vm_address_t>(wc + kGunCtrlIn, task);
    if (!gc || gc < 0x100000) return 0;
    return gc;
}

static void ForceGun(mach_vm_address_t gc, bool fire, task_t task)
{
    if (fire) {
        Write<int> (gc + kShootState, 3, task);
        Write<bool>(gc + kShootFlag1, true, task);
        Write<bool>(gc + kShootFlag2, true, task);
    } else {
        Write<int> (gc + kShootState, 2, task);
        Write<bool>(gc + kShootFlag1, false, task);
        Write<bool>(gc + kShootFlag2, false, task);
    }
    s_lastWrite = CACurrentMediaTime();
}

#pragma mark - API

void Triggerbot_Reset(void)
{
    s_firing    = false;
    s_fireStart = 0.0;
    s_fireStop  = 0.0;
    s_lastWrite = 0.0;
    s_framesIn  = 0;
    s_framesOut = 0;
}

bool Triggerbot_Update(const TriggerbotSettings& settings,
                       mach_vm_address_t localPlayer,
                       mach_vm_address_t playersDictAddr,
                       uint8_t localTeam,
                       task_t task,
                       mach_vm_address_t camera,
                       CGFloat w2sW, CGFloat w2sH)
{
    double now = CACurrentMediaTime();

    // ── Выключен ──
    if (!settings.enabled || !localPlayer || !playersDictAddr || !task || !camera) {
        if (s_firing) {
            mach_vm_address_t gc = GetGunCtrl(localPlayer, task);
            if (gc) ForceGun(gc, false, task);
            s_firing = false;
        }
        s_framesIn = 0;
        s_framesOut = 0;
        return false;
    }

    // ── Cooldown ──
    if (settings.delayMs > 0 && !s_firing && s_fireStop > 0) {
        double ms = (now - s_fireStop) * 1000.0;
        if (ms < (double)settings.delayMs) return false;
    }

    // ── GunController ──
    mach_vm_address_t gc = GetGunCtrl(localPlayer, task);
    if (!gc) { s_firing = false; s_framesIn = 0; s_framesOut = 0; return false; }

    // ── Перебор врагов ──
    using Dict = Dictionary<int, mach_vm_address_t>;
    Dict dict(task, (uintptr_t)playersDictAddr);
    int count = dict.get_Count();
    if (count <= 0) { s_framesIn = 0; s_framesOut++; goto decide; }

    {
        auto vals = dict.get_Values();
        float cx = (float)w2sW * 0.5f;
        float cy = (float)w2sH * 0.5f;
        
        // Гистерезис: вход = fov, выход = fov * 1.3
        float fovEnter = settings.fov;
        float fovExit  = settings.fov * 1.3f;
        float checkFOV = s_firing ? fovExit : fovEnter;
        
        bool anyInFOV = false;

        for (int i = 0; i < count; i++) {
            mach_vm_address_t p = vals[i];
            if (Read<uint8_t>(p + 0x79, task) == localTeam) continue;
            if (settings.visibleCheck && !IsVisible(p, task)) continue;

            mach_vm_address_t view = Read<mach_vm_address_t>(p + kCharView, task);
            if (!view) continue;
            mach_vm_address_t bm = Read<mach_vm_address_t>(view + kBipedmapIn, task);
            if (!bm) continue;

            // Проверяем 4 кости
            uint32_t bones[] = { kBoneHead, kBoneNeck, kBoneSpine1, kBoneHip };
            for (int b = 0; b < 4 && !anyInFOV; b++) {
                Vector3 boneWorld = ReadBone(bm, bones[b], task);
                if (boneWorld.x == 0.0f && boneWorld.y == 0.0f && boneWorld.z == 0.0f) continue;

                Vector3 scr = WorldToScreen(boneWorld, camera, w2sW, w2sH, task);
                if (scr.z < 0.9f) continue;

                // Если FOV Check выключен - считаем что враг всегда в FOV
                if (!settings.fovCheck) {
                    anyInFOV = true;
                } else {
                    float dx = scr.x - cx;
                    float dy = scr.y - cy;
                    float dist = sqrtf(dx * dx + dy * dy);

                    if (dist <= checkFOV) {
                        anyInFOV = true;
                    }
                }
            }
            if (anyInFOV) break;
        }

        if (anyInFOV) {
            s_framesIn++;
            s_framesOut = 0;
        } else {
            s_framesOut++;
        }
    }

decide:
    if (!s_firing) {
        // Начать стрельбу: 2 кадра подряд в FOV
        if (s_framesIn >= 2) {
            ForceGun(gc, true, task);
            s_firing    = true;
            s_fireStart = now;
        }
    } else {
        double firingMs = (now - s_fireStart) * 1000.0;

        // Остановить: 3 кадра вне FOV + hold 100ms
        if (s_framesOut >= 3 && firingMs >= 100.0) {
            ForceGun(gc, false, task);
            s_firing   = false;
            s_fireStop = now;
            s_framesIn = 0;
        } else {
            // Подтверждаем стрельбу каждые 50ms
            if (now - s_lastWrite >= 0.05) {
                ForceGun(gc, true, task);
            }
        }
    }

    return s_firing;
}
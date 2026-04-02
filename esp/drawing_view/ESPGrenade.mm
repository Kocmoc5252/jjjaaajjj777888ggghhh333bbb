//
//  ESPGrenade.mm
//

#import "ESPGrenade.h"
#import "esp.h"
#import "../unity_api/unity.h"
#import <map>
#import <vector>
#import <set>

struct GrenadeData {
    Vector3 position;
    int grenadeID;
    float lifeTime;
    float maxLifeTime;
    bool isActive;

    GrenadeData() : position(Vector3(0,0,0)), grenadeID(0), lifeTime(0), maxLifeTime(0), isActive(false) {}
};

static std::map<uintptr_t, GrenadeData> g_grenades;
static std::set<uintptr_t> g_knownGrenades;

void ESPGrenade_Update(task_t task, mach_vm_address_t unityBase, float deltaTime)
{
    if (!task || !unityBase) return;

    // Обновляем время жизни существующих гранат
    std::vector<uintptr_t> toRemove;
    for (auto& pair : g_grenades) {
        if (!pair.second.isActive) {
            pair.second.lifeTime -= deltaTime;
            if (pair.second.lifeTime <= 0) {
                toRemove.push_back(pair.first);
            }
        }
    }
    for (auto ptr : toRemove) {
        g_grenades.erase(ptr);
        g_knownGrenades.erase(ptr);
    }

    // Получаем класс гранат - GrenadeController (офсет 131051224 — статический класс)
    mach_vm_address_t grenadeClass = Read<mach_vm_address_t>(unityBase + 131051224, task);
    if (!grenadeClass) return;

    // Словарь активных гранат: либо прямо в классе (+0x30), либо в статическом блоке (+0xB8 → +0x30)
    mach_vm_address_t dictAddr = Read<mach_vm_address_t>(grenadeClass + 0x30, task);
    if (!dictAddr) {
        mach_vm_address_t staticFields = Read<mach_vm_address_t>(grenadeClass + 0xB8, task);
        if (staticFields)
            dictAddr = Read<mach_vm_address_t>(staticFields + 0x30, task);
    }
    if (!dictAddr) return;

    using dict_t = Dictionary<int, mach_vm_address_t>;
    dict_t dict(task, (uintptr_t)dictAddr);
    int count = dict.get_Count();
    if (count <= 0) return;

    auto values = dict.get_Values();

    std::set<uintptr_t> currentActive;

    for (int i = 0; i < count; i++) {
        mach_vm_address_t grenade = values[i];
        if (!grenade) continue;

        currentActive.insert((uintptr_t)grenade);

        // Transform гранаты
        mach_vm_address_t transform = Read<mach_vm_address_t>(grenade + 0x40, task);
        if (!transform) continue;

        Vector3 pos = get_position_by_transform(transform, task);

        // ID гранаты (офсет 0xC8)
        int grenadeID = Read<int>(grenade + 0xC8, task);

        // Состояние гранаты (офсет 0x6C)
        // 0 = Thrown, 1 = Stopped, 2 = Not Started, 3 = Detonated
        (void)Read<int>(grenade + 0x6C, task);

        bool isNewGrenade = (g_knownGrenades.find((uintptr_t)grenade) == g_knownGrenades.end());

        GrenadeData& data = g_grenades[(uintptr_t)grenade];
        data.position = pos;
        data.grenadeID = grenadeID;
        data.isActive = true;

        // Устанавливаем время жизни в зависимости от типа гранаты
        if (isNewGrenade) {
            g_knownGrenades.insert((uintptr_t)grenade);

            if (grenadeID == 92) { // Smoke
                data.maxLifeTime = 18.0f;
                data.lifeTime = 18.0f;
            } else if (grenadeID == 94 || grenadeID == 95) { // Molotov/Incendiary
                data.maxLifeTime = 7.0f;
                data.lifeTime = 7.0f;
            } else if (grenadeID == 91) { // HE
                data.maxLifeTime = 2.0f;
                data.lifeTime = 2.0f;
            } else if (grenadeID == 93) { // Flash
                data.maxLifeTime = 2.0f;
                data.lifeTime = 2.0f;
            } else {
                data.maxLifeTime = 5.0f;
                data.lifeTime = 5.0f;
            }
        }
    }

    // Помечаем неактивные гранаты
    for (auto& pair : g_grenades) {
        if (currentActive.find(pair.first) == currentActive.end()) {
            pair.second.isActive = false;
        }
    }
}

void ESPGrenade_Render(mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                       task_t task, NSMutableArray *outGrenadeInfo)
{
    if (!camera || !outGrenadeInfo) return;

    for (const auto& pair : g_grenades) {
        const GrenadeData& data = pair.second;

        Vector3 sc = WorldToScreen(data.position, camera, w2sW, w2sH, task);
        if (sc.z < 0.9f) continue;

        ESPGrenadeInfo info;
        info.position = CGPointMake((CGFloat)sc.x, (CGFloat)sc.y);
        info.grenadeID = data.grenadeID;
        info.lifeTime = data.lifeTime;
        info.isActive = data.isActive;

        [outGrenadeInfo addObject:[NSValue valueWithBytes:&info objCType:@encode(ESPGrenadeInfo)]];
    }
}

void ESPGrenade_Clear(void)
{
    g_grenades.clear();
    g_knownGrenades.clear();
}

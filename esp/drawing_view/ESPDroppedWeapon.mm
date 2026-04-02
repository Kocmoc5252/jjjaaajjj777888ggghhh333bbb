//
//  ESPDroppedWeapon.mm
//

#import "ESPDroppedWeapon.h"
#import "esp.h"
#import "../unity_api/unity.h"
#import "../helpers/pid.h"

void ESPDroppedWeapon_Render(task_t task, mach_vm_address_t unityBase,
                             mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                             NSMutableArray *outWeaponInfo)
{
    if (!task || !unityBase || !camera || !outWeaponInfo) return;

    // WeaponDropManager: TypeInfo -> LazySingleton -> Static -> Instance
    mach_vm_address_t weaponDropTypeInfo = Read<mach_vm_address_t>(unityBase + 131081248, task);
    if (!weaponDropTypeInfo) return;

    mach_vm_address_t dropLazySingleton = Read<mach_vm_address_t>(weaponDropTypeInfo + 0x58, task);
    if (!dropLazySingleton) return;

    mach_vm_address_t dropStatic = Read<mach_vm_address_t>(dropLazySingleton + 0xB8, task);
    if (!dropStatic) return;

    mach_vm_address_t dropInstance = Read<mach_vm_address_t>(dropStatic + 0x0, task);
    if (!dropInstance) return;

    mach_vm_address_t dictAddr = Read<mach_vm_address_t>(dropInstance + 0x30, task);
    if (!dictAddr) return;

    using dict_t = Dictionary<int, mach_vm_address_t>;
    dict_t dict(task, (uintptr_t)dictAddr);
    int count = dict.get_Count();
    if (count <= 0) return;

    auto values = dict.get_Values();

    for (int i = 0; i < count; i++) {
        mach_vm_address_t weaponDrop = values[i];
        if (!weaponDrop) continue;

        mach_vm_address_t transform = Read<mach_vm_address_t>(weaponDrop + 0x80, task);
        if (!transform) continue;

        Vector3 pos = get_position_by_transform(transform, task);
        Vector3 sc = WorldToScreen(pos, camera, w2sW, w2sH, task);
        if (sc.z < 0.9f) continue;

        mach_vm_address_t weaponryController = Read<mach_vm_address_t>(weaponDrop + 0x70, task);
        if (!weaponryController) continue;

        mach_vm_address_t currentWeapon = Read<mach_vm_address_t>(weaponryController + 0x98, task);
        if (!currentWeapon) continue;

        mach_vm_address_t weaponParams = Read<mach_vm_address_t>(currentWeapon + 0xA0, task);
        if (!weaponParams) continue;

        ESPDroppedWeaponInfo info;
        info.position = CGPointMake((CGFloat)sc.x, (CGFloat)sc.y);
        info.weaponID = Read<int>(weaponParams + 0x18, task);
        info.currentAmmo = 0;
        info.maxAmmo = 0;

        if (info.weaponID <= 65) {
            mach_vm_address_t ammunition = Read<mach_vm_address_t>(weaponParams + 0x130, task);
            if (ammunition) {
                info.maxAmmo = Read<short>(ammunition + 0x10, task);
            }
            int ammoA1 = Read<int>(currentWeapon + 0x110, task);
            int ammoA2 = Read<int>(currentWeapon + 0x114, task);
            if ((ammoA1 & 1) != 0) {
                info.currentAmmo = ammoA1 ^ ammoA2;
            } else {
                info.currentAmmo = (int)((ammoA2 & 0xFF00FF00) | ((uint8_t)ammoA2 << 16) | ((ammoA2 >> 16) & 0xFF));
            }
        }

        [outWeaponInfo addObject:[NSValue valueWithBytes:&info objCType:@encode(ESPDroppedWeaponInfo)]];
    }
}

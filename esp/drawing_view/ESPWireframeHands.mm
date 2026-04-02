//
//  ESPWireframeHands.mm
//  Wireframe хитбоксы рук локального игрока (от первого лица)
//

#import "ESPWireframeHands.h"
#import "esp.h"
#import "../unity_api/unity.h"
#import "../helpers/Vector3.h"

// ArmsAnimationController находится в PlayerController + 0xA0
static const uint32_t kArmsAnimationControllerOffset = 0xA0;

// ArmsAnimationController имеет ArmsLodGroup
// ArmsLodGroup содержит BipedMap для костей рук

typedef NS_ENUM(int, ArmBone) {
    ArmBone_LeftShoulder = 0,
    ArmBone_LeftUpperarm = 1,
    ArmBone_LeftForearm = 2,
    ArmBone_LeftHand = 3,
    ArmBone_RightShoulder = 4,
    ArmBone_RightUpperarm = 5,
    ArmBone_RightForearm = 6,
    ArmBone_RightHand = 7,
};

static mach_vm_address_t GetArmBone(mach_vm_address_t bipedMap, int bone, task_t task)
{
    if (!bipedMap) return 0;
    uint32_t offset = 0;
    switch (bone) {
        case ArmBone_LeftShoulder:  offset = 0x20;  break;
        case ArmBone_LeftUpperarm:  offset = 0x28;  break;
        case ArmBone_LeftForearm:   offset = 0x30;  break;
        case ArmBone_LeftHand:      offset = 0x38;  break;
        case ArmBone_RightShoulder: offset = 0x40;  break;
        case ArmBone_RightUpperarm: offset = 0x48;  break;
        case ArmBone_RightForearm:  offset = 0x50;  break;
        case ArmBone_RightHand:     offset = 0x58;  break;
        default: return 0;
    }
    return Read<mach_vm_address_t>(bipedMap + offset, task);
}

static Vector3 get_position(mach_vm_address_t boneTransform, task_t task)
{
    if (!boneTransform) return Vector3{0, 0, 0};
    Vector3 pos = get_position_by_transform(boneTransform, task);
    if (pos.x == 0.0f && pos.y == 0.0f && pos.z == 0.0f) {
        mach_vm_address_t position_ptr = Read<mach_vm_address_t>(boneTransform + 0xB0, task);
        if (position_ptr)
            pos = Read<Vector3>(position_ptr + 0x44, task);
    }
    return pos;
}

// Рисует капсулу (цилиндр с полусферами на концах) как wireframe
static void drawArmCapsule(CGPoint start, CGPoint end, CGFloat radiusPx, NSMutableArray *outSegments) {
    if (start.x < -1e5f || end.x < -1e5f) return;
    
    // Рисуем центральную линию
    ESPSkeletonSegment centerLine;
    centerLine.a = start;
    centerLine.b = end;
    [outSegments addObject:[NSValue valueWithBytes:&centerLine objCType:@encode(ESPSkeletonSegment)]];
    
    // Рисуем окружности на концах
    CGFloat dx = end.x - start.x;
    CGFloat dy = end.y - start.y;
    CGFloat len = sqrt(dx * dx + dy * dy);
    if (len < 0.1f) return;
    
    // Перпендикулярный вектор
    CGFloat perpX = -dy / len * radiusPx;
    CGFloat perpY = dx / len * radiusPx;
    
    // Окружность на start
    CGPoint s1 = CGPointMake(start.x + perpX, start.y + perpY);
    CGPoint s2 = CGPointMake(start.x - perpX, start.y - perpY);
    
    ESPSkeletonSegment startCircle;
    startCircle.a = s1;
    startCircle.b = s2;
    [outSegments addObject:[NSValue valueWithBytes:&startCircle objCType:@encode(ESPSkeletonSegment)]];
    
    // Окружность на end
    CGPoint e1 = CGPointMake(end.x + perpX, end.y + perpY);
    CGPoint e2 = CGPointMake(end.x - perpX, end.y - perpY);
    
    ESPSkeletonSegment endCircle;
    endCircle.a = e1;
    endCircle.b = e2;
    [outSegments addObject:[NSValue valueWithBytes:&endCircle objCType:@encode(ESPSkeletonSegment)]];
    
    // Соединяем окружности
    ESPSkeletonSegment side1;
    side1.a = s1;
    side1.b = e1;
    [outSegments addObject:[NSValue valueWithBytes:&side1 objCType:@encode(ESPSkeletonSegment)]];
    
    ESPSkeletonSegment side2;
    side2.a = s2;
    side2.b = e2;
    [outSegments addObject:[NSValue valueWithBytes:&side2 objCType:@encode(ESPSkeletonSegment)]];
}

void ESPWireframeHands_Add(mach_vm_address_t localPlayer, task_t task,
                           mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                           NSMutableArray *outSegments)
{
    if (!localPlayer || !task || !camera || !outSegments || w2sW < 10.0f || w2sH < 10.0f) return;
    
    // Используем тот же BipedMap что и для скелетона
    // view = player+0x48, bipedmap = view+0x48
    mach_vm_address_t view = Read<mach_vm_address_t>(localPlayer + 0x48, task);
    if (!view) return;
    
    mach_vm_address_t bipedmap = Read<mach_vm_address_t>(view + 0x48, task);
    if (!bipedmap) return;
    
    auto getBonePos = [&](int boneId) -> Vector3 {
        // Используем оффсеты из ESPSkeleton
        uint32_t offset = 0;
        switch (boneId) {
            case 0: offset = 0x48; break; // LeftShoulder
            case 1: offset = 0x50; break; // LeftUpperarm
            case 2: offset = 0x58; break; // LeftForearm
            case 3: offset = 0x60; break; // LeftHand
            case 4: offset = 0x68; break; // RightShoulder
            case 5: offset = 0x70; break; // RightUpperarm
            case 6: offset = 0x78; break; // RightForearm
            case 7: offset = 0x80; break; // RightHand
            default: return Vector3{0, 0, 0};
        }
        mach_vm_address_t bone = Read<mach_vm_address_t>(bipedmap + offset, task);
        if (!bone) return Vector3{0, 0, 0};
        return get_position(bone, task);
    };
    
    auto w2s = [&](Vector3 world) -> CGPoint {
        Vector3 sc = WorldToScreen(world, camera, w2sW, w2sH, task);
        return CGPointMake((CGFloat)sc.x, (CGFloat)sc.y);
    };
    
    // Левая рука
    Vector3 lShoulder = getBonePos(0);
    Vector3 lUpperarm = getBonePos(1);
    Vector3 lForearm = getBonePos(2);
    Vector3 lHand = getBonePos(3);
    
    if (lShoulder.y > 0 && lUpperarm.y > 0) {
        drawArmCapsule(w2s(lShoulder), w2s(lUpperarm), 4.0f, outSegments);
    }
    if (lUpperarm.y > 0 && lForearm.y > 0) {
        drawArmCapsule(w2s(lUpperarm), w2s(lForearm), 3.5f, outSegments);
    }
    if (lForearm.y > 0 && lHand.y > 0) {
        drawArmCapsule(w2s(lForearm), w2s(lHand), 3.0f, outSegments);
    }
    
    // Правая рука
    Vector3 rShoulder = getBonePos(4);
    Vector3 rUpperarm = getBonePos(5);
    Vector3 rForearm = getBonePos(6);
    Vector3 rHand = getBonePos(7);
    
    if (rShoulder.y > 0 && rUpperarm.y > 0) {
        drawArmCapsule(w2s(rShoulder), w2s(rUpperarm), 4.0f, outSegments);
    }
    if (rUpperarm.y > 0 && rForearm.y > 0) {
        drawArmCapsule(w2s(rUpperarm), w2s(rForearm), 3.5f, outSegments);
    }
    if (rForearm.y > 0 && rHand.y > 0) {
        drawArmCapsule(w2s(rForearm), w2s(rHand), 3.0f, outSegments);
    }
}

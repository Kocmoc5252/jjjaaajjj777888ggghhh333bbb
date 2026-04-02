//
//  ESPHitbox.mm
//  Hitbox ESP - рисует НАСТОЯЩИЕ хитбоксы как капсулы вокруг частей тела
//

#import "ESPHitbox.h"
#import "esp.h"
#import "../unity_api/unity.h"
#import "../helpers/Vector3.h"
#import <math.h>

// c_player_controller::biped_map: view = player+0x48, bipedmap = view+0x48
static const uint32_t kViewOffset     = 0x48;
static const uint32_t kBipedmapOffset = 0x48;

typedef NS_ENUM(int, Bip) {
    Bip_Head = 0,
    Bip_Neck = 1,
    Bip_Spine1 = 2,
    Bip_Spine2 = 3,
    Bip_LeftUpperarm = 4,
    Bip_LeftForearm = 5,
    Bip_LeftHand = 6,
    Bip_LeftShoulder = 7,
    Bip_RightShoulder = 8,
    Bip_RightUpperarm = 9,
    Bip_RightForearm = 10,
    Bip_RightHand = 11,
    Bip_Hip = 12,
    Bip_LeftUpLeg = 13,
    Bip_LeftLeg = 14,
    Bip_LeftFoot = 15,
    Bip_RightUpLeg = 16,
    Bip_RightLeg = 17,
    Bip_RightFoot = 18,
};

static mach_vm_address_t GetBone(mach_vm_address_t bipedMap, int bone, task_t task)
{
    if (!bipedMap) return 0;
    uint32_t offset = 0;
    switch (bone) {
        case Bip_Head:          offset = 0x20;  break;
        case Bip_Neck:          offset = 0x28;  break;
        case Bip_Spine1:        offset = 0x38;  break;
        case Bip_Spine2:        offset = 0x40;  break;
        case Bip_LeftShoulder:  offset = 0x48;  break;
        case Bip_LeftUpperarm:  offset = 0x50;  break;
        case Bip_LeftForearm:   offset = 0x58;  break;
        case Bip_LeftHand:      offset = 0x60;  break;
        case Bip_RightShoulder: offset = 0x68;  break;
        case Bip_RightUpperarm: offset = 0x70;  break;
        case Bip_RightForearm:  offset = 0x78;  break;
        case Bip_RightHand:     offset = 0x80;  break;
        case Bip_Hip:           offset = 0x88;  break;
        case Bip_LeftUpLeg:     offset = 0x90;  break;
        case Bip_LeftLeg:       offset = 0x98;  break;
        case Bip_LeftFoot:      offset = 0xA0;  break;
        case Bip_RightUpLeg:    offset = 0xB0;  break;
        case Bip_RightLeg:      offset = 0xB8;  break;
        case Bip_RightFoot:     offset = 0xC0;  break;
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

// Рисует капсулу (цилиндр с полусферами на концах) между двумя точками
static void drawCapsule(Vector3 start, Vector3 end, float radius, 
                       mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH, task_t task,
                       NSMutableArray *outSegments)
{
    auto w2s = [&](Vector3 world) -> CGPoint {
        Vector3 sc = WorldToScreen(world, camera, w2sW, w2sH, task);
        if (sc.z <= 0.0f) return CGPointMake(-1e6f, -1e6f);
        return CGPointMake((CGFloat)sc.x, (CGFloat)sc.y);
    };
    
    auto addLine = [&](Vector3 p1, Vector3 p2) {
        CGPoint s1 = w2s(p1);
        CGPoint s2 = w2s(p2);
        if (s1.x < -1e5f || s2.x < -1e5f) return;
        
        ESPSkeletonSegment seg;
        seg.a = s1;
        seg.b = s2;
        [outSegments addObject:[NSValue valueWithBytes:&seg objCType:@encode(ESPSkeletonSegment)]];
    };
    
    // Вектор направления капсулы
    Vector3 dir = {end.x - start.x, end.y - start.y, end.z - start.z};
    float length = sqrtf(dir.x*dir.x + dir.y*dir.y + dir.z*dir.z);
    if (length < 0.01f) return;
    
    // Нормализуем направление
    dir.x /= length;
    dir.y /= length;
    dir.z /= length;
    
    // Находим перпендикулярные векторы для создания окружности
    Vector3 up = {0, 1, 0};
    if (fabsf(dir.y) > 0.9f) up = Vector3{1, 0, 0};
    
    // Первый перпендикуляр (cross product)
    Vector3 perp1 = {
        dir.y * up.z - dir.z * up.y,
        dir.z * up.x - dir.x * up.z,
        dir.x * up.y - dir.y * up.x
    };
    float len1 = sqrtf(perp1.x*perp1.x + perp1.y*perp1.y + perp1.z*perp1.z);
    perp1.x /= len1; perp1.y /= len1; perp1.z /= len1;
    
    // Второй перпендикуляр
    Vector3 perp2 = {
        dir.y * perp1.z - dir.z * perp1.y,
        dir.z * perp1.x - dir.x * perp1.z,
        dir.x * perp1.y - dir.y * perp1.x
    };
    
    // Рисуем капсулу как 8 линий вдоль и окружности на концах
    const int segments = 8;  // 8 сегментов для окружности
    
    for (int i = 0; i < segments; i++) {
        float angle1 = (float)i / segments * 2.0f * M_PI;
        float angle2 = (float)(i + 1) / segments * 2.0f * M_PI;
        
        float cos1 = cosf(angle1), sin1 = sinf(angle1);
        float cos2 = cosf(angle2), sin2 = sinf(angle2);
        
        // Точки на окружности
        Vector3 offset1 = {
            (perp1.x * cos1 + perp2.x * sin1) * radius,
            (perp1.y * cos1 + perp2.y * sin1) * radius,
            (perp1.z * cos1 + perp2.z * sin1) * radius
        };
        
        Vector3 offset2 = {
            (perp1.x * cos2 + perp2.x * sin2) * radius,
            (perp1.y * cos2 + perp2.y * sin2) * radius,
            (perp1.z * cos2 + perp2.z * sin2) * radius
        };
        
        // Окружность на start
        Vector3 startCircle1 = {start.x + offset1.x, start.y + offset1.y, start.z + offset1.z};
        Vector3 startCircle2 = {start.x + offset2.x, start.y + offset2.y, start.z + offset2.z};
        addLine(startCircle1, startCircle2);
        
        // Окружность на end
        Vector3 endCircle1 = {end.x + offset1.x, end.y + offset1.y, end.z + offset1.z};
        Vector3 endCircle2 = {end.x + offset2.x, end.y + offset2.y, end.z + offset2.z};
        addLine(endCircle1, endCircle2);
        
        // Линии вдоль капсулы (каждые 2 сегмента)
        if (i % 2 == 0) {
            addLine(startCircle1, endCircle1);
        }
    }
}

void ESPHitbox_Add(mach_vm_address_t player_addr, task_t task,
                   mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                   NSMutableArray *outSegments)
{
    if (!player_addr || !task || !camera || !outSegments || w2sW < 10.0f || w2sH < 10.0f) return;
    
    // Получаем view и bipedmap
    mach_vm_address_t view = Read<mach_vm_address_t>(player_addr + kViewOffset, task);
    if (!view) return;
    
    // ВАЖНО: Включаем видимость костей за стеной
    Write<bool>(view + 0x30, true, task);
    
    mach_vm_address_t bipedmap = Read<mach_vm_address_t>(view + kBipedmapOffset, task);
    if (!bipedmap) return;
    
    auto getBonePos = [&](int boneId) -> Vector3 {
        mach_vm_address_t bone = GetBone(bipedmap, boneId, task);
        if (!bone) return Vector3{0, 0, 0};
        return get_position(bone, task);
    };
    
    // Радиусы для разных частей тела (в метрах)
    const float headRadius = 0.12f;      // Голова
    const float neckRadius = 0.08f;      // Шея
    const float torsoRadius = 0.15f;     // Торс
    const float armRadius = 0.06f;       // Руки
    const float legRadius = 0.08f;       // Ноги
    
    // Голова (сфера)
    Vector3 head = getBonePos(Bip_Head);
    Vector3 neck = getBonePos(Bip_Neck);
    if (head.y > 0 && neck.y > 0) {
        drawCapsule(neck, head, headRadius, camera, w2sW, w2sH, task, outSegments);
    }
    
    // Шея и верхний торс
    Vector3 spine2 = getBonePos(Bip_Spine2);
    if (neck.y > 0 && spine2.y > 0) {
        drawCapsule(spine2, neck, neckRadius, camera, w2sW, w2sH, task, outSegments);
    }
    
    // Торс
    Vector3 spine1 = getBonePos(Bip_Spine1);
    if (spine2.y > 0 && spine1.y > 0) {
        drawCapsule(spine1, spine2, torsoRadius, camera, w2sW, w2sH, task, outSegments);
    }
    
    // Нижний торс
    Vector3 hip = getBonePos(Bip_Hip);
    if (spine1.y > 0 && hip.y > 0) {
        drawCapsule(hip, spine1, torsoRadius, camera, w2sW, w2sH, task, outSegments);
    }
    
    // Левая рука
    Vector3 lShoulder = getBonePos(Bip_LeftShoulder);
    Vector3 lUpperarm = getBonePos(Bip_LeftUpperarm);
    Vector3 lForearm = getBonePos(Bip_LeftForearm);
    Vector3 lHand = getBonePos(Bip_LeftHand);
    
    if (lShoulder.y > 0 && lUpperarm.y > 0) {
        drawCapsule(lShoulder, lUpperarm, armRadius, camera, w2sW, w2sH, task, outSegments);
    }
    if (lUpperarm.y > 0 && lForearm.y > 0) {
        drawCapsule(lUpperarm, lForearm, armRadius, camera, w2sW, w2sH, task, outSegments);
    }
    if (lForearm.y > 0 && lHand.y > 0) {
        drawCapsule(lForearm, lHand, armRadius * 0.8f, camera, w2sW, w2sH, task, outSegments);
    }
    
    // Правая рука
    Vector3 rShoulder = getBonePos(Bip_RightShoulder);
    Vector3 rUpperarm = getBonePos(Bip_RightUpperarm);
    Vector3 rForearm = getBonePos(Bip_RightForearm);
    Vector3 rHand = getBonePos(Bip_RightHand);
    
    if (rShoulder.y > 0 && rUpperarm.y > 0) {
        drawCapsule(rShoulder, rUpperarm, armRadius, camera, w2sW, w2sH, task, outSegments);
    }
    if (rUpperarm.y > 0 && rForearm.y > 0) {
        drawCapsule(rUpperarm, rForearm, armRadius, camera, w2sW, w2sH, task, outSegments);
    }
    if (rForearm.y > 0 && rHand.y > 0) {
        drawCapsule(rForearm, rHand, armRadius * 0.8f, camera, w2sW, w2sH, task, outSegments);
    }
    
    // Левая нога
    Vector3 lUpLeg = getBonePos(Bip_LeftUpLeg);
    Vector3 lLeg = getBonePos(Bip_LeftLeg);
    Vector3 lFoot = getBonePos(Bip_LeftFoot);
    
    if (hip.y > 0 && lUpLeg.y > 0) {
        drawCapsule(hip, lUpLeg, legRadius, camera, w2sW, w2sH, task, outSegments);
    }
    if (lUpLeg.y > 0 && lLeg.y > 0) {
        drawCapsule(lUpLeg, lLeg, legRadius, camera, w2sW, w2sH, task, outSegments);
    }
    if (lLeg.y > 0 && lFoot.y > 0) {
        drawCapsule(lLeg, lFoot, legRadius * 0.7f, camera, w2sW, w2sH, task, outSegments);
    }
    
    // Правая нога
    Vector3 rUpLeg = getBonePos(Bip_RightUpLeg);
    Vector3 rLeg = getBonePos(Bip_RightLeg);
    Vector3 rFoot = getBonePos(Bip_RightFoot);
    
    if (hip.y > 0 && rUpLeg.y > 0) {
        drawCapsule(hip, rUpLeg, legRadius, camera, w2sW, w2sH, task, outSegments);
    }
    if (rUpLeg.y > 0 && rLeg.y > 0) {
        drawCapsule(rUpLeg, rLeg, legRadius, camera, w2sW, w2sH, task, outSegments);
    }
    if (rLeg.y > 0 && rFoot.y > 0) {
        drawCapsule(rLeg, rFoot, legRadius * 0.7f, camera, w2sW, w2sH, task, outSegments);
    }
}

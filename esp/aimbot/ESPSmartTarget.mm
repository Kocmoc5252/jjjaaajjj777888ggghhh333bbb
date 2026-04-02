//  ESPSmartTarget.mm
//  Smart Targeting: подсветка кости + nearest bone aimbot

#import "ESPSmartTarget.h"
#import "../drawing_view/esp.h"
#import "../unity_api/unity.h"
#import "../helpers/Vector3.h"
#import <math.h>

#pragma mark - Offsets

static const uint32_t kCharView   = 0x48;
static const uint32_t kBipedmapIn = 0x48;
static const uint32_t kOcclCtrl   = 0xB0;
static const uint32_t kVisState   = 0x34;
static const uint32_t kOcclState  = 0x38;

// Все кости и их зоны
struct BoneInfo {
    uint32_t offset;    // оффсет в BipedMap
    int zone;           // BodyZone
    const char *name;
};

static const BoneInfo kBones[] = {
    { 0x20, BodyZone_Head,     "Head"          },  // 0
    { 0x28, BodyZone_Neck,     "Neck"          },  // 1
    { 0x38, BodyZone_Chest,    "Spine1"        },  // 2
    { 0x40, BodyZone_Chest,    "Spine2"        },  // 3
    { 0x48, BodyZone_LeftArm,  "LShoulder"     },  // 4
    { 0x50, BodyZone_LeftArm,  "LUpperarm"     },  // 5
    { 0x58, BodyZone_LeftArm,  "LForearm"      },  // 6
    { 0x60, BodyZone_LeftArm,  "LHand"         },  // 7
    { 0x68, BodyZone_RightArm, "RShoulder"     },  // 8
    { 0x70, BodyZone_RightArm, "RUpperarm"     },  // 9
    { 0x78, BodyZone_RightArm, "RForearm"      },  // 10
    { 0x80, BodyZone_RightArm, "RHand"         },  // 11
    { 0x88, BodyZone_Stomach,  "Hip"           },  // 12
    { 0x90, BodyZone_LeftLeg,  "LThigh"        },  // 13
    { 0x98, BodyZone_LeftLeg,  "LCalf"         },  // 14
    { 0xA0, BodyZone_LeftLeg,  "LFoot"         },  // 15
    { 0xB0, BodyZone_RightLeg, "RThigh"        },  // 16
    { 0xB8, BodyZone_RightLeg, "RCalf"         },  // 17
    { 0xC0, BodyZone_RightLeg, "RFoot"         },  // 18
};

static const int kBoneCount = 19;

// Какие кости соединять для подсветки зоны
// [зона] → пары индексов в kBones
struct BoneConnection { int a; int b; };

static const BoneConnection kZoneConnections_Head[]     = { {0,1} };
static const BoneConnection kZoneConnections_Neck[]     = { {1,2}, {1,4}, {1,8} };
static const BoneConnection kZoneConnections_Chest[]    = { {2,3}, {1,2} };
static const BoneConnection kZoneConnections_Stomach[]  = { {3,12}, {12,13}, {12,16} };
static const BoneConnection kZoneConnections_LeftArm[]  = { {4,5}, {5,6}, {6,7} };
static const BoneConnection kZoneConnections_RightArm[] = { {8,9}, {9,10}, {10,11} };
static const BoneConnection kZoneConnections_LeftLeg[]  = { {13,14}, {14,15} };
static const BoneConnection kZoneConnections_RightLeg[] = { {16,17}, {17,18} };

struct ZoneConnectionSet {
    const BoneConnection *conns;
    int count;
};

static const ZoneConnectionSet kZoneSets[] = {
    { kZoneConnections_Head,     1 }, // BodyZone_Head
    { kZoneConnections_Neck,     3 }, // BodyZone_Neck
    { kZoneConnections_Chest,    2 }, // BodyZone_Chest
    { kZoneConnections_Stomach,  3 }, // BodyZone_Stomach
    { kZoneConnections_LeftArm,  3 }, // BodyZone_LeftArm
    { kZoneConnections_RightArm, 3 }, // BodyZone_RightArm
    { kZoneConnections_LeftLeg,  2 }, // BodyZone_LeftLeg
    { kZoneConnections_RightLeg, 2 }, // BodyZone_RightLeg
};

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

static void AddSeg(CGPoint a, CGPoint b, NSMutableArray *out)
{
    if (!out || a.x < -1e5f || b.x < -1e5f) return;
    
    ESPSkeletonSegment seg = { a, b };
    [out addObject:[NSValue valueWithBytes:&seg objCType:@encode(ESPSkeletonSegment)]];
}

// Кружок вокруг точки
static void AddCircle(CGPoint center, float radius, int segments, NSMutableArray *out)
{
    if (!out) return;
    
    for (int i = 0; i < segments; i++) {
        float a1 = (float)i / (float)segments * 2.0f * M_PI;
        float a2 = (float)(i + 1) / (float)segments * 2.0f * M_PI;
        
        CGPoint p1 = CGPointMake(center.x + cosf(a1) * radius,
                                center.y + sinf(a1) * radius);
        CGPoint p2 = CGPointMake(center.x + cosf(a2) * radius,
                                center.y + sinf(a2) * radius);
        
        AddSeg(p1, p2, out);
    }
}

// Ромб вокруг точки (для хедшота)
static void AddDiamond(CGPoint c, float size, NSMutableArray *out)
{
    if (!out) return;
    
    CGPoint top    = CGPointMake(c.x, c.y - size);
    CGPoint right  = CGPointMake(c.x + size, c.y);
    CGPoint bottom = CGPointMake(c.x, c.y + size);
    CGPoint left   = CGPointMake(c.x - size, c.y);
    
    AddSeg(top, right, out);
    AddSeg(right, bottom, out);
    AddSeg(bottom, left, out);
    AddSeg(left, top, out);
}

#pragma mark - Zone info

NSString* ESPSmartTarget_ZoneName(int zone)
{
    switch (zone) {
        case BodyZone_Head:     return @"HEAD";
        case BodyZone_Neck:     return @"NECK";
        case BodyZone_Chest:    return @"CHEST";
        case BodyZone_Stomach:  return @"STOMACH";
        case BodyZone_LeftArm:  return @"L.ARM";
        case BodyZone_RightArm: return @"R.ARM";
        case BodyZone_LeftLeg:  return @"L.LEG";
        case BodyZone_RightLeg: return @"R.LEG";
        default: return @"—";
    }
}

float ESPSmartTarget_DamageMultiplier(int zone)
{
    switch (zone) {
        case BodyZone_Head:     return 4.0f;
        case BodyZone_Neck:     return 2.0f;
        case BodyZone_Chest:    return 1.0f;
        case BodyZone_Stomach:  return 0.85f;
        case BodyZone_LeftArm:
        case BodyZone_RightArm: return 0.75f;
        case BodyZone_LeftLeg:
        case BodyZone_RightLeg: return 0.75f;
        default: return 1.0f;
    }
}

#pragma mark - Main

SmartTargetResult ESPSmartTarget_Update(mach_vm_address_t playersDictAddr,
                                        uint8_t localTeam,
                                        task_t task,
                                        mach_vm_address_t camera,
                                        CGFloat w2sW, CGFloat w2sH,
                                        float fovRadius,
                                        bool visibleCheck,
                                        int preferredTargetType,  // 0=Head, 1=Neck, 2=Chest, 3=Body
                                        NSMutableArray *outHighlight,
                                        NSMutableArray *outTargetCircle,
                                        NSMutableArray *outTargetLine)
{
    SmartTargetResult result = {};
    result.hasTarget = false;
    result.targetBoneZone = BodyZone_None;
    result.distToCenter = 99999.0f;
    
    if (!playersDictAddr || !task || !camera) return result;
    
    float cx = (float)w2sW * 0.5f;
    float cy = (float)w2sH * 0.5f;
    
    using Dict = Dictionary<int, mach_vm_address_t>;
    Dict dict(task, (uintptr_t)playersDictAddr);
    int count = dict.get_Count();
    if (count <= 0) return result;
    
    auto vals = dict.get_Values();
    
    // ── Ищем ближайшую кость ко всем врагам ──
    float globalBestDist = 99999.0f;
    int globalBestBone = -1;
    mach_vm_address_t bestPlayer = 0;
    CGPoint bestBoneScreen = CGPointMake(-1e6f, -1e6f);
    
    // Кэш экранных позиций костей лучшего врага
    CGPoint bestBoneScreens[kBoneCount];
    for (int j = 0; j < kBoneCount; j++)
        bestBoneScreens[j] = CGPointMake(-1e6f, -1e6f);
    
    for (int i = 0; i < count; i++) {
        mach_vm_address_t p = vals[i];
        
        if (Read<uint8_t>(p + 0x79, task) == localTeam) continue;
        
        if (visibleCheck && !IsVisible(p, task)) continue;
        
        mach_vm_address_t view = Read<mach_vm_address_t>(p + kCharView, task);
        if (!view) continue;
        
        mach_vm_address_t bm = Read<mach_vm_address_t>(view + kBipedmapIn, task);
        if (!bm) continue;
        
        // Быстрая проверка: читаем голову, если далеко — скип весь скелет
        Vector3 headWorld = ReadBone(bm, 0x20, task);
        if (headWorld.x == 0.0f && headWorld.y == 0.0f) continue;
        
        Vector3 headScr = WorldToScreen(headWorld, camera, w2sW, w2sH, task);
        if (headScr.z < 0.9f) continue;
        
        // Грубая проверка расстояния по голове
        float roughDist = sqrtf((headScr.x - cx) * (headScr.x - cx) +
                               (headScr.y - cy) * (headScr.y - cy));
        
        // Если голова дальше FOV+200px — скелет точно не попадёт
        if (roughDist > fovRadius + 200.0f) continue;
        
        // Полный перебор костей с фильтрацией по типу цели
        CGPoint screens[kBoneCount];
        for (int j = 0; j < kBoneCount; j++) {
            // Фильтрация по типу цели
            bool shouldCheckBone = false;
            switch (preferredTargetType) {
                case 0: // Head only
                    shouldCheckBone = (kBones[j].zone == BodyZone_Head);
                    break;
                case 1: // Neck only
                    shouldCheckBone = (kBones[j].zone == BodyZone_Neck);
                    break;
                case 2: // Chest only
                    shouldCheckBone = (kBones[j].zone == BodyZone_Chest);
                    break;
                case 3: // Body (Stomach + Arms + Legs)
                    shouldCheckBone = (kBones[j].zone == BodyZone_Stomach || 
                                     kBones[j].zone == BodyZone_LeftArm || 
                                     kBones[j].zone == BodyZone_RightArm ||
                                     kBones[j].zone == BodyZone_LeftLeg ||
                                     kBones[j].zone == BodyZone_RightLeg);
                    break;
                default: // All bones (fallback)
                    shouldCheckBone = true;
                    break;
            }
            
            if (!shouldCheckBone) {
                screens[j] = CGPointMake(-1e6f, -1e6f);
                continue;
            }
            
            Vector3 boneWorld = ReadBone(bm, kBones[j].offset, task);
            if (boneWorld.x == 0.0f && boneWorld.y == 0.0f && boneWorld.z == 0.0f) {
                screens[j] = CGPointMake(-1e6f, -1e6f);
                continue;
            }
            
            Vector3 scr = WorldToScreen(boneWorld, camera, w2sW, w2sH, task);
            if (scr.z < 0.9f) {
                screens[j] = CGPointMake(-1e6f, -1e6f);
                continue;
            }
            
            screens[j] = CGPointMake(scr.x, scr.y);
            
            float dx = scr.x - cx;
            float dy = scr.y - cy;
            float dist = sqrtf(dx * dx + dy * dy);
            
            if (dist < fovRadius && dist < globalBestDist) {
                globalBestDist = dist;
                globalBestBone = j;
                bestPlayer = p;
                bestBoneScreen = screens[j];
            }
        }
        
        // Если этот враг — лучший, сохраняем все экранные позиции
        if (bestPlayer == p) {
            for (int j = 0; j < kBoneCount; j++)
                bestBoneScreens[j] = screens[j];
        }
    }
    
    if (globalBestBone < 0) return result;
    
    // ── Заполняем результат ──
    result.hasTarget = true;
    result.targetBoneZone = kBones[globalBestBone].zone;
    result.distToCenter = globalBestDist;
    result.boneScreenPos = bestBoneScreen;
    result.boneOffset = kBones[globalBestBone].offset;
    result.playerAddr = bestPlayer;
    
    // ── Визуал 1: подсвеченные кости зоны ──
    if (outHighlight && result.targetBoneZone >= 0 && result.targetBoneZone <= 7) {
        const ZoneConnectionSet& set = kZoneSets[result.targetBoneZone];
        for (int c = 0; c < set.count; c++) {
            CGPoint a = bestBoneScreens[set.conns[c].a];
            CGPoint b = bestBoneScreens[set.conns[c].b];
            AddSeg(a, b, outHighlight);
        }
    }
    
    // ── Визуал 2: маркер на целевой кости ──
    if (outTargetCircle && bestBoneScreen.x > -1e5f) {
        if (result.targetBoneZone == BodyZone_Head) {
            // Голова: ромб (headshot indicator)
            AddDiamond(bestBoneScreen, 6.0f, outTargetCircle);
        } else {
            // Остальное: кружок
            AddCircle(bestBoneScreen, 5.0f, 16, outTargetCircle);
        }
        
        // Маленький крестик в центре кости
        float cs = 2.0f;
        AddSeg(CGPointMake(bestBoneScreen.x - cs, bestBoneScreen.y),
               CGPointMake(bestBoneScreen.x + cs, bestBoneScreen.y), outTargetCircle);
        AddSeg(CGPointMake(bestBoneScreen.x, bestBoneScreen.y - cs),
               CGPointMake(bestBoneScreen.x, bestBoneScreen.y + cs), outTargetCircle);
    }
    
    // ── Визуал 3: линия от прицела до кости ──
    if (outTargetLine && bestBoneScreen.x > -1e5f) {
        // Пунктирная линия от центра экрана до кости
        CGPoint from = CGPointMake(cx, cy);
        CGPoint to = bestBoneScreen;
        
        float dx = to.x - from.x;
        float dy = to.y - from.y;
        float len = sqrtf(dx * dx + dy * dy);
        
        if (len > 8.0f) {
            // Начинаем от 4px от центра (чтобы не перекрывать прицел)
            float dirX = dx / len;
            float dirY = dy / len;
            float startOff = 4.0f;
            float endOff = 4.0f;  // не доходим до кости 4px
            float dashLen = 4.0f;
            float gapLen = 3.0f;
            
            float pos = startOff;
            while (pos < len - endOff) {
                float segEnd = pos + dashLen;
                if (segEnd > len - endOff) segEnd = len - endOff;
                
                CGPoint a = CGPointMake(from.x + dirX * pos, from.y + dirY * pos);
                CGPoint b = CGPointMake(from.x + dirX * segEnd, from.y + dirY * segEnd);
                AddSeg(a, b, outTargetLine);
                
                pos = segEnd + gapLen;
            }
        }
    }
    
    return result;
}
//
//  ESPRadar.mm
//  Радар с стрелками к противникам за спиной
//

#import "ESPRadar.h"
#import "esp.h"
#import "ESPPlayerPosition.h"
#import "../unity_api/unity.h"
#include <math.h>

#pragma mark - Constants

static const float kRadarRadius = 60.0f;
static const float kArrowLength = 35.0f;
static const float kArrowHeadSize = 8.0f;
static const float kBehindAngleThreshold = 100.0f; 

#pragma mark - Helpers

static void addSegment(CGPoint a, CGPoint b, NSMutableArray *outSegments)
{
    ESPSkeletonSegment seg = { a, b };
    [outSegments addObject:[NSValue valueWithBytes:&seg objCType:@encode(ESPSkeletonSegment)]];
}

static float calculateDistance(Vector3 a, Vector3 b)
{
    float dx = b.x - a.x;
    float dy = b.y - a.y;
    float dz = b.z - a.z;
    return sqrtf(dx*dx + dy*dy + dz*dz);
}


static Vector3 getCameraForward(mach_vm_address_t camera, task_t task)
{
    mach_vm_address_t internal = Read<mach_vm_address_t>(camera + 0x10, task);
    if (!internal) return Vector3(0, 0, 1);
    
    // Читаем view matrix
    c_matrix mtx = Read<c_matrix>(internal + 0x100, task);
    

    Vector3 forward;
    forward.x = -mtx[0][2];
    forward.y = -mtx[1][2];
    forward.z = -mtx[2][2];
    
    return forward;
}


static float getHorizontalAngle(Vector3 forward, Vector3 toEnemy)
{

    float fx = forward.x, fz = forward.z;
    float ex = toEnemy.x, ez = toEnemy.z;
    
    float fLen = sqrtf(fx*fx + fz*fz);
    float eLen = sqrtf(ex*ex + ez*ez);
    
    if (fLen < 0.001f || eLen < 0.001f) return 0.0f;
    
    fx /= fLen; fz /= fLen;
    ex /= eLen; ez /= eLen;
    
  
    float angle = atan2f(ez, ex) - atan2f(fz, fx);

    while (angle > M_PI) angle -= 2.0f * M_PI;
    while (angle < -M_PI) angle += 2.0f * M_PI;
    

    return angle * 180.0f / M_PI;
}

#pragma mark - Public Functions

void ESPRadar_AddCenterDecor(CGFloat w2sW, CGFloat w2sH, NSMutableArray *outSegments)
{
    if (!outSegments) return;
    
    CGFloat centerX = w2sW / 2.0f;
    CGFloat centerY = w2sH / 2.0f;
    

    const int circleSegments = 48;
    for (int i = 0; i < circleSegments; i++) {
        float angle1 = (float)i / circleSegments * 2.0f * M_PI;
        float angle2 = (float)(i + 1) / circleSegments * 2.0f * M_PI;
        
        CGPoint p1 = CGPointMake(centerX + cosf(angle1) * kRadarRadius,
                                centerY + sinf(angle1) * kRadarRadius);
        CGPoint p2 = CGPointMake(centerX + cosf(angle2) * kRadarRadius,
                                centerY + sinf(angle2) * kRadarRadius);
        
        addSegment(p1, p2, outSegments);
    }
    
  
    CGFloat crossSize = 8.0f;
    addSegment(CGPointMake(centerX - crossSize, centerY),
              CGPointMake(centerX + crossSize, centerY),
              outSegments);
    addSegment(CGPointMake(centerX, centerY - crossSize),
              CGPointMake(centerX, centerY + crossSize),
              outSegments);
}

void ESPRadar_Add(mach_vm_address_t player_addr, task_t task, 
                  mach_vm_address_t camera, mach_vm_address_t localPlayer,
                  CGFloat w2sW, CGFloat w2sH, NSMutableArray *outSegments)
{
    if (w2sW < 10.0f || w2sH < 10.0f || !outSegments || !localPlayer || !camera) return;


    Vector3 localPos;
    if (!ESPPlayerPosition_Get(localPlayer, task, &localPos)) return;
    
  
    Vector3 enemyPos;
    if (!ESPPlayerPosition_Get(player_addr, task, &enemyPos)) return;
    
  
    Vector3 toEnemy;
    toEnemy.x = enemyPos.x - localPos.x;
    toEnemy.y = enemyPos.y - localPos.y;
    toEnemy.z = enemyPos.z - localPos.z;
    

    Vector3 forward = getCameraForward(camera, task);
    
 
    float angle = getHorizontalAngle(forward, toEnemy);
    
  
    float absAngle = fabsf(angle);
    if (absAngle < kBehindAngleThreshold) return; // Противник спереди, не показываем
    
  
    float distance = calculateDistance(localPos, enemyPos);
    
   
    CGFloat centerX = w2sW / 2.0f;
    CGFloat centerY = w2sH / 2.0f;
    
   
    float arrowAngle = -angle * M_PI / 180.0f;
    
   
    CGFloat arrowStartX = centerX + cosf(arrowAngle) * kRadarRadius;
    CGFloat arrowStartY = centerY + sinf(arrowAngle) * kRadarRadius;
    

    CGFloat arrowEndX = centerX + cosf(arrowAngle) * (kRadarRadius + kArrowLength);
    CGFloat arrowEndY = centerY + sinf(arrowAngle) * (kRadarRadius + kArrowLength);
    
    
    addSegment(CGPointMake(arrowStartX, arrowStartY), 
               CGPointMake(arrowEndX, arrowEndY), 
               outSegments);

    float headAngle1 = arrowAngle + 2.8f;
    float headAngle2 = arrowAngle - 2.8f;
    
    CGFloat headX1 = arrowEndX - cosf(headAngle1) * kArrowHeadSize;
    CGFloat headY1 = arrowEndY - sinf(headAngle1) * kArrowHeadSize;
    CGFloat headX2 = arrowEndX - cosf(headAngle2) * kArrowHeadSize;
    CGFloat headY2 = arrowEndY - sinf(headAngle2) * kArrowHeadSize;
    
    addSegment(CGPointMake(arrowEndX, arrowEndY), 
               CGPointMake(headX1, headY1), 
               outSegments);
    addSegment(CGPointMake(arrowEndX, arrowEndY), 
               CGPointMake(headX2, headY2), 
               outSegments);
    

    if (distance < 10.0f) { 
        CGFloat midX = (arrowStartX + arrowEndX) / 2.0f;
        CGFloat midY = (arrowStartY + arrowEndY) / 2.0f;
        CGFloat dotSize = 3.0f;
        
        addSegment(CGPointMake(midX - dotSize, midY),
                  CGPointMake(midX + dotSize, midY),
                  outSegments);
        addSegment(CGPointMake(midX, midY - dotSize),
                  CGPointMake(midX, midY + dotSize),
                  outSegments);
    }
}
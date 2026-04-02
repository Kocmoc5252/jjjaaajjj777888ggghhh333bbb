//
//  ESPWireframeHands.h
//  Wireframe хитбоксы рук локального игрока (от первого лица)
//

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <mach/mach.h>

#pragma once

struct ESPSkeletonSegment;

// Добавляет wireframe хитбоксы рук локального игрока
void ESPWireframeHands_Add(mach_vm_address_t localPlayer, task_t task,
                           mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                           NSMutableArray *outSegments);

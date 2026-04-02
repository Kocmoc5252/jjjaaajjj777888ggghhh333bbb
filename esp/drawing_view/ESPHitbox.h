//
//  ESPHitbox.h
//  Hitbox ESP - показывает хитбоксы частей тела (голова, торс, руки, ноги)
//

#ifndef ESPHitbox_h
#define ESPHitbox_h

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <mach/mach.h>

// Добавляет хитбоксы игрока в массив сегментов
void ESPHitbox_Add(mach_vm_address_t player_addr, task_t task,
                   mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                   NSMutableArray *outSegments);

#endif /* ESPHitbox_h */

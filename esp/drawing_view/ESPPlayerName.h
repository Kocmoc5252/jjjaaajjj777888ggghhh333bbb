//
//  ESPPlayerName.h
//  Displays player nicknames below the 3D box in black color, fixed size
//

#ifndef ESPPlayerName_h
#define ESPPlayerName_h

#import <Foundation/Foundation.h>
#import "../helpers/pid.h"
#import "../unity_api/unity.h"

void ESPPlayerName_Add(mach_vm_address_t player_addr, task_t task,
                       mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                       NSMutableArray *outNameInfos);

#endif /* ESPPlayerName_h */

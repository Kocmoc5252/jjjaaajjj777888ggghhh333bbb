//
//  HitSound.mm
//  Hit Sound - воспроизводит звук при попадании в игрока (только ТВОИ попадания через Collider)
//

#import "HitSound.h"
#import "KillSound.h"
#import "../unity_api/unity.h"
#import <AVFoundation/AVFoundation.h>
#import <math.h>

#pragma mark - Storage

static BOOL g_hitSoundEnabled = YES;
static NSInteger g_hitSoundType = 0;
static AVAudioPlayer *g_audioPlayer = nil;

// Debounce для предотвращения спама
static NSTimeInterval g_lastHitTime = 0;
static const NSTimeInterval kHitSoundDebounce = 0.1;  // 100ms между звуками

// Отслеживание последнего обработанного hitData (чтобы не воспроизводить звук дважды)
static uintptr_t g_lastProcessedHitData = 0;

#pragma mark - Helpers

static void PlayHitSound(void)
{
    // Проверка debounce
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    if (now - g_lastHitTime < kHitSoundDebounce) {
        return;  // Слишком рано, пропускаем
    }
    g_lastHitTime = now;
    
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        @autoreleasepool {
            // Настраиваем аудио сессию для микширования с игрой
            NSError *sessionError = nil;
            AVAudioSession *audioSession = [AVAudioSession sharedInstance];
            [audioSession setCategory:AVAudioSessionCategoryAmbient error:&sessionError];
            [audioSession setActive:YES error:&sessionError];
            
            // Останавливаем предыдущий звук если играет
            if (g_audioPlayer && [g_audioPlayer isPlaying]) {
                [g_audioPlayer stop];
            }
            
            // Выбираем звук в зависимости от типа
            NSString *soundName = nil;
            NSString *soundExt = @"wav";
            
            switch (g_hitSoundType) {
                case 0: soundName = @"fatality"; break;
                case 1: soundName = @"stapler"; break;
                case 2: soundName = @"skeet"; soundExt = @"mp3"; break;
                case 3: soundName = @"rust_headshot"; break;
                case 4: soundName = @"realistic"; break;
                case 5: soundName = @"bubble"; break;
                case 6: soundName = @"neverlose"; break;
                default: soundName = @"fatality"; break;
            }
            
            // Загружаем звук из Resources
            NSString *soundPath = [[NSBundle mainBundle] pathForResource:soundName ofType:soundExt];
            if (!soundPath) {
                return;
            }
            
            NSURL *soundURL = [NSURL fileURLWithPath:soundPath];
            NSError *error = nil;
            
            AVAudioPlayer *player = [[AVAudioPlayer alloc] initWithContentsOfURL:soundURL error:&error];
            if (error) {
                return;
            }
            
            player.volume = 0.3;
            
            dispatch_async(dispatch_get_main_queue(), ^{
                g_audioPlayer = player;
                [g_audioPlayer prepareToPlay];
                [g_audioPlayer play];
            });
        }
    });
}

// Вспомогательные структуры для чтения BulletArray (копия из ESPBulletTracer)
template <typename T>
struct hitSoundMonoArray {
    uintptr_t klass;
    uintptr_t monitor;
    uintptr_t bounds;
    int max_length;

    task_t m_task;
    uintptr_t m_addr;

    hitSoundMonoArray(task_t task, uintptr_t addr) : m_task(task), m_addr(addr) {
        if (!addr) {
            max_length = 0;
            return;
        }
        klass = Read<uintptr_t>(addr + 0x0, task);
        monitor = Read<uintptr_t>(addr + 0x8, task);
        bounds = Read<uintptr_t>(addr + 0x10, task);
        max_length = Read<int>(addr + 0x18, task);
    }

    int getLength() { return max_length; }

    T operator[](int index) {
        if (index < 0 || index >= max_length) return T();
        return Read<T>(m_addr + 0x20 + index * sizeof(T), m_task);
    }
};

template <typename T>
struct hitSoundMonoList {
    uintptr_t klass;
    uintptr_t monitor;
    uintptr_t items;
    int size;
    int version;

    task_t m_task;
    uintptr_t m_addr;

    hitSoundMonoList(task_t task, uintptr_t addr) : m_task(task), m_addr(addr) {
        if (!addr) {
            size = 0;
            items = 0;
            return;
        }
        klass = Read<uintptr_t>(addr + 0x0, task);
        monitor = Read<uintptr_t>(addr + 0x8, task);
        items = Read<uintptr_t>(addr + 0x10, task);
        size = Read<int>(addr + 0x18, task);
        version = Read<int>(addr + 0x1C, task);
    }

    int getSize() { return size; }
    uintptr_t getItems() { return items; }
};

#pragma mark - Public Functions

void HitSound_Init(void)
{
    g_hitSoundEnabled = YES;
    g_audioPlayer = nil;
    g_lastHitTime = 0;
    g_lastProcessedHitData = 0;
}

void HitSound_Update(mach_vm_address_t localPlayer, task_t task)
{
    if (!g_hitSoundEnabled || !localPlayer || !task) {
        return;
    }

    // Используем BulletTracer - отслеживаем ТВОИ выстрелы
    mach_vm_address_t weaponry = Read<mach_vm_address_t>(localPlayer + 0x88, task);
    if (!weaponry) return;

    mach_vm_address_t weaponController = Read<mach_vm_address_t>(weaponry + 0xA0, task);
    if (!weaponController) return;

    mach_vm_address_t weaponParams = Read<mach_vm_address_t>(weaponController + 0xA0, task);
    if (!weaponParams) return;

    int weaponID = Read<int>(weaponParams + 0x18, task);
    if (weaponID > 70) return;

    mach_vm_address_t bulletListAddr = Read<mach_vm_address_t>(weaponController + 0x190, task);
    if (!bulletListAddr) return;

    hitSoundMonoList<uintptr_t> bulletList(task, (uintptr_t)bulletListAddr);
    if (!bulletList.getItems() || bulletList.getSize() <= 0) return;

    uintptr_t itemsArray = bulletList.getItems();
    int listSize = bulletList.getSize();
    
    // Получаем команду локального игрока
    uint8_t localTeam = Read<uint8_t>(localPlayer + 0x79, task);

    // Проходим по каждому BulletArray в списке
    for (int i = 0; i < listSize; ++i) {
        uintptr_t bulletArray = Read<uintptr_t>(itemsArray + 0x20 + (size_t)i * sizeof(uintptr_t), task);
        if (!bulletArray) continue;

        // Получаем массив HitData внутри BulletArray (офсет 0x18)
        uintptr_t hitDataArray = Read<uintptr_t>(bulletArray + 0x18, task);
        if (!hitDataArray) continue;

        hitSoundMonoArray<uintptr_t> hitArray(task, hitDataArray);
        int capacity = hitArray.getLength();
        if (capacity <= 0) continue;

        // Проходим по всем HitData
        for (int j = 0; j < capacity; ++j) {
            uintptr_t hitData = hitArray[j];

            if (!hitData || hitData == g_lastProcessedHitData) break;

            // Читаем Collider (офсет 0x28) - ТОЧНЫЙ объект в который попала пуля
            mach_vm_address_t collider = Read<mach_vm_address_t>(hitData + 0x28, task);
            if (!collider) continue;
            
            // Collider наследуется от Component
            // Component имеет GameObject (офсет 0x18)
            mach_vm_address_t gameObject = Read<mach_vm_address_t>(collider + 0x18, task);
            if (!gameObject) continue;
            
            // Получаем Transform из GameObject (офсет 0x10)
            mach_vm_address_t transform = Read<mach_vm_address_t>(gameObject + 0x10, task);
            if (!transform) continue;
            
            // Ищем PlayerController в родительских объектах (до 10 уровней вверх)
            mach_vm_address_t currentTransform = transform;
            mach_vm_address_t hitPlayerController = 0;
            
            for (int level = 0; level < 10; level++) {
                if (!currentTransform) break;
                
                // Получаем GameObject из Transform (офсет 0x18)
                mach_vm_address_t go = Read<mach_vm_address_t>(currentTransform + 0x18, task);
                if (!go) break;
                
                // Проверяем это PlayerController?
                // У PlayerController есть уникальные поля:
                // - Team на офсете 0x79 (должен быть 0 или 1)
                // - Health на офсете 0x7C (должен быть 0-100)
                
                uint8_t team = Read<uint8_t>(go + 0x79, task);
                if (team == 0 || team == 1) {
                    // Проверяем что это не локальный игрок
                    if (go != localPlayer) {
                        // Проверяем что это враг
                        if (team != localTeam) {
                            // Проверяем что у него есть здоровье (валидация)
                            float health = Read<float>(go + 0x7C, task);
                            if (health > 0 && health <= 100) {
                                hitPlayerController = go;
                                break;
                            }
                        }
                    }
                }
                
                // Переходим к родительскому Transform (офсет 0x30)
                currentTransform = Read<mach_vm_address_t>(currentTransform + 0x30, task);
            }
            
            // Если попали в игрока - воспроизводим звук
            if (hitPlayerController) {
                PlayHitSound();
                
                // Регистрируем попадание для KillSound
                KillSound_RegisterHit(hitPlayerController);

                // Запоминаем последний обработанный hitData
                if (j == capacity - 1) {
                    g_lastProcessedHitData = hitData;
                }
                
                // Воспроизводим только один звук за раз
                return;
            }
        }
    }
}

void HitSound_SetEnabled(BOOL enabled)
{
    g_hitSoundEnabled = enabled;
    if (!enabled && g_audioPlayer) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([g_audioPlayer isPlaying]) {
                [g_audioPlayer stop];
            }
            g_audioPlayer = nil;
        });
    }
}

BOOL HitSound_IsEnabled(void)
{
    return g_hitSoundEnabled;
}

void HitSound_SetType(NSInteger type)
{
    g_hitSoundType = type;
}

NSInteger HitSound_GetType(void)
{
    return g_hitSoundType;
}

void HitSound_Cleanup(void)
{
    if (g_audioPlayer) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([g_audioPlayer isPlaying]) {
                [g_audioPlayer stop];
            }
            g_audioPlayer = nil;
        });
    }
    g_lastProcessedHitData = 0;
}

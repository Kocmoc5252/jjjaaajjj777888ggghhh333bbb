//
//  KillSound.mm
//  Kill Sound - воспроизводит звук при убийстве игрока (только твои убийства)
//

#import "KillSound.h"
#import "../unity_api/unity.h"
#import <AVFoundation/AVFoundation.h>

#pragma mark - Storage

static BOOL g_killSoundEnabled = NO;
static NSInteger g_killSoundType = 0;
static AVAudioPlayer *g_killAudioPlayer = nil;

// Debounce для предотвращения спама
static NSTimeInterval g_lastKillTime = 0;
static const NSTimeInterval kKillSoundDebounce = 0.3;  // 300ms между звуками

// Отслеживание врагов по которым ты попал
struct DamagedEnemy {
    uintptr_t playerAddr;
    NSTimeInterval timestamp;
    float lastHealth;
};

static std::vector<DamagedEnemy> g_damagedEnemies;
static const NSTimeInterval kDamageTimeout = 3.0;  // 3 секунды на убийство после попадания

#pragma mark - Helpers

static void PlayKillSound(void)
{
    // Проверка debounce
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    if (now - g_lastKillTime < kKillSoundDebounce) {
        return;
    }
    g_lastKillTime = now;
    
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        @autoreleasepool {
            NSError *sessionError = nil;
            AVAudioSession *audioSession = [AVAudioSession sharedInstance];
            [audioSession setCategory:AVAudioSessionCategoryAmbient error:&sessionError];
            [audioSession setActive:YES error:&sessionError];
            
            if (g_killAudioPlayer && [g_killAudioPlayer isPlaying]) {
                [g_killAudioPlayer stop];
            }
            
            NSString *soundName = nil;
            NSString *soundExt = @"wav";
            
            switch (g_killSoundType) {
                case 0: soundName = @"fatality"; break;
                case 1: soundName = @"stapler"; break;
                case 2: soundName = @"skeet"; soundExt = @"mp3"; break;
                case 3: soundName = @"rust_headshot"; break;
                case 4: soundName = @"realistic"; break;
                case 5: soundName = @"bubble"; break;
                case 6: soundName = @"neverlose"; break;
                default: soundName = @"fatality"; break;
            }
            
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
            
            player.volume = 0.5;
            
            dispatch_async(dispatch_get_main_queue(), ^{
                g_killAudioPlayer = player;
                [g_killAudioPlayer prepareToPlay];
                [g_killAudioPlayer play];
            });
        }
    });
}

// Вспомогательные структуры для чтения BulletArray
template <typename T>
struct killSoundMonoArray {
    uintptr_t klass;
    uintptr_t monitor;
    uintptr_t bounds;
    int max_length;

    task_t m_task;
    uintptr_t m_addr;

    killSoundMonoArray(task_t task, uintptr_t addr) : m_task(task), m_addr(addr) {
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
struct killSoundMonoList {
    uintptr_t klass;
    uintptr_t monitor;
    uintptr_t items;
    int size;
    int version;

    task_t m_task;
    uintptr_t m_addr;

    killSoundMonoList(task_t task, uintptr_t addr) : m_task(task), m_addr(addr) {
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

void KillSound_Init(void)
{
    g_killSoundEnabled = NO;
    g_killSoundType = 0;
    g_killAudioPlayer = nil;
    g_lastKillTime = 0;
    g_damagedEnemies.clear();
}

// Регистрация попадания в игрока (вызывается из HitSound когда ты попал)
void KillSound_RegisterHit(mach_vm_address_t playerAddr)
{
    if (!g_killSoundEnabled || !playerAddr) return;
    
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    
    // Проверяем есть ли уже этот игрок в списке
    for (auto& de : g_damagedEnemies) {
        if (de.playerAddr == (uintptr_t)playerAddr) {
            de.timestamp = now;  // Обновляем время
            return;
        }
    }
    
    // Добавляем нового поврежденного врага
    DamagedEnemy de;
    de.playerAddr = (uintptr_t)playerAddr;
    de.timestamp = now;
    de.lastHealth = 100.0f;  // Не важно, будем проверять <= 0
    g_damagedEnemies.push_back(de);
}

void KillSound_Update(mach_vm_address_t localPlayer, task_t task)
{
    if (!g_killSoundEnabled || !localPlayer || !task) {
        return;
    }
    
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    
    // Очищаем старые записи (старше 3 секунд)
    g_damagedEnemies.erase(
        std::remove_if(g_damagedEnemies.begin(), g_damagedEnemies.end(),
            [now](const DamagedEnemy& de) {
                return (now - de.timestamp) > kDamageTimeout;
            }),
        g_damagedEnemies.end()
    );
    
    // Проверяем мертвых врагов из списка поврежденных
    for (auto it = g_damagedEnemies.begin(); it != g_damagedEnemies.end(); ) {
        // Читаем здоровье игрока
        float health = Read<float>(it->playerAddr + 0x7C, task);
        
        // Если здоровье <= 0 - игрок мертв, это твое убийство!
        if (health <= 0) {
            PlayKillSound();
            it = g_damagedEnemies.erase(it);
            return;  // Один звук за раз
        } else {
            ++it;
        }
    }
}

void KillSound_SetEnabled(BOOL enabled)
{
    g_killSoundEnabled = enabled;
    if (!enabled && g_killAudioPlayer) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([g_killAudioPlayer isPlaying]) {
                [g_killAudioPlayer stop];
            }
            g_killAudioPlayer = nil;
        });
    }
}

BOOL KillSound_IsEnabled(void)
{
    return g_killSoundEnabled;
}

void KillSound_SetType(NSInteger type)
{
    g_killSoundType = type;
}

NSInteger KillSound_GetType(void)
{
    return g_killSoundType;
}

void KillSound_Cleanup(void)
{
    if (g_killAudioPlayer) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([g_killAudioPlayer isPlaying]) {
                [g_killAudioPlayer stop];
            }
            g_killAudioPlayer = nil;
        });
    }
    g_damagedEnemies.clear();
}

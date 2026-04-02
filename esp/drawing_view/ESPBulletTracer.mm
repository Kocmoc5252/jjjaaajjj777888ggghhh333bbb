//
//  ESPBulletTracer.mm
//

#import "ESPBulletTracer.h"
#import "esp.h"
#import "../unity_api/unity.h"
#import <vector>

#pragma mark - Storage

static std::vector<BulletHit> g_bulletHits;
static uintptr_t g_lastHitPointer = 0;
static const float kMaxBulletLifetime = 2.0f;  // Увеличено с 1.5 до 2.0 секунд
static BOOL g_tracerEnabled = YES;
static BOOL g_tracerGlowEnabled = NO;  // Glow effect
static const int kMaxTracers = 50;  // Максимум трассеров для производительности

#pragma mark - Helpers

template <typename T>
struct tracerMonoArray {
    uintptr_t klass;
    uintptr_t monitor;
    uintptr_t bounds;
    int max_length;

    task_t m_task;
    uintptr_t m_addr;

    tracerMonoArray(task_t task, uintptr_t addr) : m_task(task), m_addr(addr) {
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
struct tracerMonoList {
    uintptr_t klass;
    uintptr_t monitor;
    uintptr_t items;
    int size;
    int version;

    task_t m_task;
    uintptr_t m_addr;

    tracerMonoList(task_t task, uintptr_t addr) : m_task(task), m_addr(addr) {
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

static void addSegment(CGPoint a, CGPoint b, NSMutableArray *outSegments, float alpha)
{
    if (a.x < -1e5f || b.x < -1e5f) return;

    ESPSkeletonSegment seg = { a, b };
    [outSegments addObject:[NSValue valueWithBytes:&seg objCType:@encode(ESPSkeletonSegment)]];
}

#pragma mark - Public Functions

void ESPBulletTracer_Update(mach_vm_address_t localPlayer, task_t task, float deltaTime)
{
    if (!g_tracerEnabled || !localPlayer || !task) {
        return;
    }

    // Обновляем время жизни и opacity существующих трассеров
    if (!g_bulletHits.empty()) {
        for (auto& hit : g_bulletHits) {
            hit.lifetime -= deltaTime;
            
            // Fade in: 0.05 сек (быстрое появление)
            if (hit.opacity < 1.0f) {
                hit.opacity += deltaTime / 0.05f;  // Fade in за 0.05 сек
                if (hit.opacity > 1.0f) hit.opacity = 1.0f;
            }
            
            // Fade out: 0.1 сек перед исчезновением (медленное затухание)
            if (hit.lifetime < 0.1f && hit.lifetime > 0.0f) {
                hit.opacity = hit.lifetime / 0.1f;  // Fade out за последние 0.1 сек
            }
        }
        
        // Удаляем трассеры с истекшим временем жизни
        g_bulletHits.erase(
            std::remove_if(g_bulletHits.begin(), g_bulletHits.end(),
                [](const BulletHit& hit) {
                    return hit.lifetime <= 0.0f;
                }),
            g_bulletHits.end()
        );
    }
    
    // Ограничиваем количество трассеров для производительности
    if (g_bulletHits.size() >= kMaxTracers) {
        g_bulletHits.erase(g_bulletHits.begin());
    }

    // WeaponryController (офсет 0x88) - ОБНОВЛЕНО
    mach_vm_address_t weaponry = Read<mach_vm_address_t>(localPlayer + 0x88, task);
    if (!weaponry) return;

    // WeaponController (офсет 0xA0) - ОБНОВЛЕНО
    mach_vm_address_t weaponController = Read<mach_vm_address_t>(weaponry + 0xA0, task);
    if (!weaponController) return;

    // WeaponParameters (офсет 0xA0)
    mach_vm_address_t weaponParams = Read<mach_vm_address_t>(weaponController + 0xA0, task);
    if (!weaponParams) return;

    int weaponID = Read<int>(weaponParams + 0x18, task);
    if (weaponID > 70) return;

    mach_vm_address_t bulletListAddr = Read<mach_vm_address_t>(weaponController + 0x190, task);
    if (!bulletListAddr) return;

    tracerMonoList<uintptr_t> bulletList(task, (uintptr_t)bulletListAddr);
    if (!bulletList.getItems() || bulletList.getSize() <= 0) return;

    uintptr_t itemsArray = bulletList.getItems();
    int listSize = bulletList.getSize();
    
    // Получаем позицию камеры локального игрока (для start position трассеров)
    Vector3 cameraPos = {0, 0, 0};
    
    // PlayerMainCamera находится на офсете 0xE0
    mach_vm_address_t playerMainCamera = Read<mach_vm_address_t>(localPlayer + 0xE0, task);
    if (playerMainCamera) {
        // PlayerMainCamera наследуется от MonoBehaviour, у него есть Transform
        // Transform находится на офсете 0x10 (стандартный офсет для Component)
        mach_vm_address_t cameraTransform = Read<mach_vm_address_t>(playerMainCamera + 0x10, task);
        if (cameraTransform) {
            // Читаем позицию из Transform
            // Position находится на офсете 0x90 (стандартный офсет для Transform)
            cameraPos = Read<Vector3>(cameraTransform + 0x90, task);
        }
    }
    
    // Если не удалось получить позицию камеры, используем позицию игрока
    if (cameraPos.x == 0 && cameraPos.y == 0 && cameraPos.z == 0) {
        // Получаем Transform игрока
        mach_vm_address_t playerTransform = Read<mach_vm_address_t>(localPlayer + 0x10, task);
        if (playerTransform) {
            cameraPos = Read<Vector3>(playerTransform + 0x90, task);
            // Добавляем высоту глаз (~1.6м)
            cameraPos.y += 1.6f;
        }
    }

    // Проходим по каждому BulletArray в списке
    for (int i = 0; i < listSize; ++i) {
        uintptr_t bulletArray = Read<uintptr_t>(itemsArray + 0x20 + (size_t)i * sizeof(uintptr_t), task);
        if (!bulletArray) continue;

        // Получаем массив HitData внутри BulletArray (офсет 0x18)
        uintptr_t hitDataArray = Read<uintptr_t>(bulletArray + 0x18, task);
        if (!hitDataArray) continue;

        tracerMonoArray<uintptr_t> hitArray(task, hitDataArray);
        int capacity = hitArray.getLength();
        if (capacity <= 0) continue;

        // Проходим по всем HitData
        for (int j = 0; j < capacity; ++j) {
            uintptr_t hitData = hitArray[j];

            if (!hitData || hitData == g_lastHitPointer) break;

            // Читаем start и end позиции
            // Start position (офсет 0x10) - GDEFABDFAEGBGGF (не используем, берем от камеры)
            // Vector3 startPos = Read<Vector3>(hitData + 0x10, task);
            // End position (офсет 0x1C) - FCBEHFDDHAECGHC
            Vector3 endPos = Read<Vector3>(hitData + 0x1C, task);
            
            // Проверяем валидность end позиции
            if (endPos.x == 0 && endPos.y == 0 && endPos.z == 0) continue;
            
            // Используем позицию камеры как start position (трассеры летят от игрока)
            Vector3 startPos = cameraPos;
            if (startPos.x == 0 && startPos.y == 0 && startPos.z == 0) {
                // Если камера не найдена, используем оригинальную start позицию
                startPos = Read<Vector3>(hitData + 0x10, task);
                if (startPos.x == 0 && startPos.y == 0 && startPos.z == 0) continue;
            }

            // Добавляем новый трассер
            g_bulletHits.push_back(BulletHit(startPos, endPos));

            // Запоминаем последний обработанный hitData
            if (j == capacity - 1) {
                g_lastHitPointer = hitData;
            }
        }
    }
}

void ESPBulletTracer_Render(mach_vm_address_t camera, CGFloat w2sW, CGFloat w2sH,
                            task_t task, NSMutableArray *outSegments)
{
    if (!g_tracerEnabled || g_bulletHits.empty() || !camera || !outSegments) return;

    for (const auto& hit : g_bulletHits) {
        if (hit.lifetime <= 0.0f) continue;

        // Конвертируем start и end в экранные координаты
        Vector3 startScreen = WorldToScreen(hit.start, camera, w2sW, w2sH, task);
        Vector3 endScreen = WorldToScreen(hit.end, camera, w2sW, w2sH, task);

        if (startScreen.z < 0.9f || endScreen.z < 0.9f) continue;

        // Вычисляем альфа канал (прозрачность) на основе времени жизни
        float alpha = hit.lifetime / kMaxBulletLifetime;

        CGPoint start = CGPointMake((CGFloat)startScreen.x, (CGFloat)startScreen.y);
        CGPoint end = CGPointMake((CGFloat)endScreen.x, (CGFloat)endScreen.y);

        // Добавляем линию трассера
        addSegment(start, end, outSegments, alpha);
    }
}

void ESPBulletTracer_Clear(void)
{
    g_bulletHits.clear();
    g_lastHitPointer = 0;
}

void ESPBulletTracer_SetEnabled(BOOL enabled)
{
    g_tracerEnabled = enabled;
    if (!enabled) {
        ESPBulletTracer_Clear();
    }
}

BOOL ESPBulletTracer_IsEnabled(void)
{
    return g_tracerEnabled;
}

void ESPBulletTracer_SetGlowEnabled(BOOL enabled)
{
    g_tracerGlowEnabled = enabled;
}

BOOL ESPBulletTracer_IsGlowEnabled(void)
{
    return g_tracerGlowEnabled;
}

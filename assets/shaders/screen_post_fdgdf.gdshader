shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture,
repeat_disable, filter_nearest;

// Общая интенсивность эффекта
uniform float intensity : hint_range(0.0, 1.0) = 0.8;

// Скорость смены артефактов
uniform float speed : hint_range(1.0, 60.0) = 24.0;

// Количество артефактов
uniform float density : hint_range(0.0, 1.0) = 0.35;

// Смещение изображения
uniform float distortion : hint_range(0.0, 0.2) = 0.06;

// Разделение RGB
uniform float rgb_split : hint_range(0.0, 0.1) = 0.015;

// Количество цветных артефактов
uniform float color_amount : hint_range(0.0, 1.0) = 0.4;

// Сила шума
uniform float noise_strength : hint_range(0.0, 1.0) = 0.15;

// Инверсия цветов
uniform float invert_amount : hint_range(0.0, 1.0) = 0.15;


// Псевдослучайное число
float random(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7)))
        * 43758.5453);
}


// Случайный цвет
vec3 random_color(vec2 p) {
    return vec3(
        random(p + 1.0),
        random(p + 5.0),
        random(p + 9.0)
    );
}


void fragment() {
    vec2 uv = SCREEN_UV;
    vec2 original_uv = uv;

    // Дискретное время для резкой смены кадров
    float t = floor(TIME * speed);

    // Горизонтальные полосы
    float row = floor(uv.y * 45.0);
    float row_noise = random(vec2(row, t));

    if (row_noise < density) {
        float offset = random(vec2(row + 10.0, t));
        uv.x += (offset - 0.5) * distortion * intensity;
    }

    // Крупные смещённые блоки
    vec2 block_size = vec2(8.0, 16.0);
    vec2 block = floor(original_uv * block_size);

    float block_noise = random(block + t);

    if (block_noise < density * 0.4) {
        uv.x += (random(block + t + 2.0) - 0.5)
            * distortion * 2.0 * intensity;

        uv.y += (random(block + t + 7.0) - 0.5)
            * distortion * intensity;
    }

    // RGB Split
    float split = rgb_split * intensity;

    split *= random(vec2(t, 3.0)) * 2.0;

    float r = texture(screen_texture,
        uv + vec2(split, 0.0)).r;

    float g = texture(screen_texture, uv).g;

    float b = texture(screen_texture,
        uv - vec2(split, 0.0)).b;

    vec3 color = vec3(r, g, b);

    // Разнообразные цветные прямоугольники
    vec2 grid = vec2(12.0, 24.0);

    grid.x += floor(random(vec2(t, 1.0)) * 20.0);
    grid.y += floor(random(vec2(t, 2.0)) * 40.0);

    vec2 cell = floor(original_uv * grid);

    float cell_noise = random(cell + t * 2.0);

    if (cell_noise < color_amount * density) {
        vec3 glitch_color = random_color(cell + t);

        color = mix(
            color,
            glitch_color,
            intensity
        );
    }

    // Инверсия отдельных блоков
    vec2 inv_cell = floor(original_uv * vec2(6.0, 12.0));

    float inv = random(inv_cell + t + 50.0);

    if (inv < invert_amount * density) {
        color = mix(color, 1.0 - color, intensity);
    }

    // Мелкий цифровой шум
    float grain = random(
        floor(original_uv * vec2(1920.0, 1080.0)) + t
    );

    color += (grain - 0.5) * noise_strength * intensity;

    // Случайные цветные полосы
    float stripe = floor(original_uv.y * 150.0);

    float stripe_noise = random(vec2(stripe, t + 100.0));

    if (stripe_noise < density * 0.1) {
        color = mix(
            color,
            random_color(vec2(stripe, t)),
            intensity * 0.8
        );
    }

    COLOR = vec4(color, 1.0);
}
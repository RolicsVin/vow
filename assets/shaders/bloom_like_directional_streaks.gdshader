shader_type canvas_item;

uniform float threshold : hint_range(0.0, 1.0) = 0.8;
uniform float intensity : hint_range(0.0, 10.0) = 2.0;
uniform float streak_length : hint_range(0.0, 1.0) = 0.2;
uniform float angle : hint_range(0.0, 360.0) = 0.0;
uniform int samples : hint_range(5, 500) = 20;

// Прозрачность исходной текстуры
uniform float texture_alpha : hint_range(0.0, 1.0) = 1.0;

// Прозрачность блика
uniform float streak_alpha : hint_range(0.0, 1.0) = 1.0;

void fragment() {
    vec4 tex_color = texture(TEXTURE, UV);

    float rad = radians(angle);
    vec2 dir = vec2(cos(rad), sin(rad));

    vec4 streak_color = vec4(0.0);
    float total_weight = 0.0;

    for (int i = -samples; i <= samples; i++) {
        float t = float(i) / float(samples);
        float weight = 1.0 - abs(t);

        vec2 offset = dir * t * streak_length;
        vec4 sample_color = texture(TEXTURE, UV + offset);

        float brightness = max(
            max(sample_color.r, sample_color.g),
            sample_color.b
        );

        if (brightness > threshold) {
            float contribution = 
                (brightness - threshold) / max(1.0 - threshold, 0.0001);

            streak_color += sample_color * contribution * weight;
        }

        total_weight += weight;
    }

    if (total_weight > 0.0) {
        streak_color /= total_weight;
    }

    // Цвет блика с учётом интенсивности
    vec3 streak_rgb = streak_color.rgb * intensity;

    // Независимая прозрачность
    float base_a = tex_color.a * texture_alpha;
    float streak_a = clamp(streak_color.a * intensity, 0.0, 1.0) * streak_alpha;

    // Объединение текстуры и блика
    vec3 final_rgb = tex_color.rgb * base_a + streak_rgb * streak_alpha;
    float final_alpha = max(base_a, streak_a);

    // Компенсация стандартного alpha blending
    if (final_alpha > 0.0001) {
        final_rgb /= final_alpha;
    }

    COLOR = vec4(final_rgb, final_alpha);
}
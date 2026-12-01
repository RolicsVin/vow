// Настраиваемое размытие для TextureRect (круговое гауссово ядро)
shader_type canvas_item;

group_uniforms blur;
uniform float blur_radius : hint_range(0.0, 64.0, 0.1) = 8.0; // Радиус размытия в пикселях текстуры
uniform int quality : hint_range(1, 12, 1) = 6; // Число шагов от центра (чем больше, тем плавнее и тяжелее)
uniform float falloff : hint_range(0.5, 8.0, 0.1) = 3.0; // Скорость затухания весов (больше = мягче по краям)
uniform float blur_amount : hint_range(0.0, 1.0, 0.01) = 1.0; // Смешивание оригинала и размытия

group_uniforms color;
uniform vec4 tint_color : source_color = vec4(1.0); // Цветовой оттенок результата
uniform float brightness : hint_range(0.0, 2.0, 0.01) = 1.0; // Яркость результата
uniform float opacity : hint_range(0.0, 1.0, 0.01) = 1.0; // Общая непрозрачность

group_uniforms edges;
uniform bool clamp_edges = false; // Растягивать краевые пиксели вместо прозрачности за границей

varying vec4 vertex_color; // Цвет modulate узла

void vertex() {
	// Сохраняем modulate узла, чтобы применить его после размытия
	vertex_color = COLOR;
}

// Берёт цвет текстуры с учётом режима краёв (текстура передаётся аргументом)
vec4 sample_texture(sampler2D source_texture, vec2 uv) {
	if (clamp_edges) {
		return texture(source_texture, clamp(uv, vec2(0.0), vec2(1.0)));
	}
	// Вне границ текстуры считаем пиксели прозрачными
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return vec4(0.0);
	}
	return texture(source_texture, uv);
}

void fragment() {
	vec4 original = texture(TEXTURE, UV);
	vec4 accumulated = vec4(0.0); // Сумма цветов с премультиплицированной альфой
	float weight_sum = 0.0; // Сумма весов

	float steps = float(quality);

	for (int x = -quality; x <= quality; x++) {
		for (int y = -quality; y <= quality; y++) {
			vec2 point = vec2(float(x), float(y)) / steps; // Нормализованная позиция в ядре
			float distance_squared = dot(point, point);

			// Пропускаем точки за пределами круга
			if (distance_squared > 1.0) {
				continue;
			}

			float weight = exp(-distance_squared * falloff);
			vec2 offset = point * blur_radius * TEXTURE_PIXEL_SIZE;
			vec4 texel = sample_texture(TEXTURE, UV + offset);

			// Премультиплицируем, чтобы прозрачные пиксели не давали тёмный ореол
			accumulated += vec4(texel.rgb * texel.a, texel.a) * weight;
			weight_sum += weight;
		}
	}

	accumulated /= weight_sum;

	// Возвращаем обычную (непремультиплицированную) альфу
	vec4 blurred = vec4(accumulated.rgb / max(accumulated.a, 0.00001), accumulated.a);

	vec4 result = mix(original, blurred, blur_amount);
	result.rgb *= tint_color.rgb * brightness;
	result.a *= tint_color.a * opacity;

	COLOR = result * vertex_color;
}
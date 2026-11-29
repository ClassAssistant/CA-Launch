#version 440

// 圆角裁切：用圆角矩形的有向距离场（SDF）算每个像素的覆盖率，
// 在边缘做 1px 的 smoothstep 过渡，得到抗锯齿的平滑弧线。
// 与 PCL（WPF 的 CornerRadius 裁切）思路一致：按几何形状裁，而不是打阈值遮罩。

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float cardWidth;
    float cardHeight;
    float cornerRadius;
};

layout(binding = 1) uniform sampler2D source;

void main()
{
    vec4 c = texture(source, qt_TexCoord0);

    vec2 size = vec2(cardWidth, cardHeight);
    vec2 p = qt_TexCoord0 * size;
    vec2 centre = size * 0.5;
    vec2 q = abs(p - centre) - (centre - vec2(cornerRadius));
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - cornerRadius;

    float coverage = 1.0 - smoothstep(-1.0, 0.0, d);

    fragColor = c * coverage * qt_Opacity;
}

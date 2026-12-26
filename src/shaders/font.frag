#version 300 es

#ifdef GL_ES
precision mediump float;
#endif

in vec2 texCoords;
in vec4 tintColor;

out vec4 color;

uniform sampler2D tex;
uniform sampler2D palette;

void main() {
    color = tintColor * texture(tex, texCoords).r;
}

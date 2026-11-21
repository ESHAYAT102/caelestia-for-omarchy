#!/bin/bash
# Recompiles the Dither shaders (needs qt6-shadertools). The .qsb files are committed, so this is only
# needed after editing a .frag. GLSL targets exclude "100 es" (texelFetch / integer ops need 300 es).
cd "$(dirname "$0")" || exit 1
for f in dither particles; do
  /usr/lib/qt6/bin/qsb --glsl "300 es,330" --hlsl 50 --msl 12 -o "$f.frag.qsb" "$f.frag" || exit 1
done

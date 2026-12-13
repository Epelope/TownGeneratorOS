// Lights the flat map: photo textures, one sun with shadows, shading in the gaps, moving-looking water.
// init(box) once, then draw(app = the map as drawn, data = material/height/direction, labels,
// mpp = metres per pixel, x0, y0 = the top left corner in metres) for every new view.
window.hdLight = {};
window.hdLight.init = async function (box) {
  // layer order matches the material numbers in HDView
  const TEX = ['leafy_grass', 'cobblestone_floor_08', 'dirt_floor', 'brown_mud_03', 'coast_sand_01',
    'clay_roof_tiles_02', 'roof_slates_02', 'thatch_roof_angled', 'weathered_brown_planks', 'rustic_stone_wall_02', 'forest_leaves_02'];
  const load = src => new Promise((ok, no) => { const i = new Image(); i.onload = () => ok(i); i.onerror = no; i.src = src; });
  const out = document.createElement('canvas'), text = document.createElement('canvas');
  for (const c of [out, text]) { c.style.cssText = 'position:absolute;left:0;top:0;width:100%;height:100%'; box.appendChild(c); }
  const gl = out.getContext('webgl2', { preserveDrawingBuffer: true });

  const array = async (unit, kind) => {
    const imgs = await Promise.all(TEX.map(n => load(`hd/${n}_${kind}.jpg`)));
    const S = 1024, tmp = document.createElement('canvas');
    tmp.width = tmp.height = S;
    const c = tmp.getContext('2d', { willReadFrequently: true });
    gl.activeTexture(gl.TEXTURE0 + unit);
    gl.bindTexture(gl.TEXTURE_2D_ARRAY, gl.createTexture());
    gl.texStorage3D(gl.TEXTURE_2D_ARRAY, 11, gl.RGBA8, S, S, TEX.length);
    imgs.forEach((im, k) => {
      c.drawImage(im, 0, 0, S, S);
      gl.texSubImage3D(gl.TEXTURE_2D_ARRAY, 0, 0, 0, k, S, S, 1, gl.RGBA, gl.UNSIGNED_BYTE, c.getImageData(0, 0, S, S));
    });
    gl.generateMipmap(gl.TEXTURE_2D_ARRAY);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
  };
  const flat = (unit, canvas, filter) => {
    gl.activeTexture(gl.TEXTURE0 + unit);
    gl.bindTexture(gl.TEXTURE_2D, unit ? dataTex : appTex);
    gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL, gl.NONE);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, canvas);
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, filter], [gl.TEXTURE_MAG_FILTER, filter],
      [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
  };
  const appTex = gl.createTexture(), dataTex = gl.createTexture();
  await array(2, 'diff');
  await array(3, 'nor');

  const vs = `#version 300 es
  void main(){ vec2 p = vec2((gl_VertexID<<1)&2, gl_VertexID&2); gl_Position = vec4(p*2.0-1.0, 0.0, 1.0); }`;
  const fs = `#version 300 es
  precision highp float; precision highp sampler2DArray;
  uniform sampler2D uApp, uData; uniform sampler2DArray uDiff, uNor;
  uniform vec2 uRes, uOrigin; uniform float uMpp;
  out vec4 frag;
  const float SIZE[11] = float[](6.0, 3.2, 5.0, 4.0, 4.0, 2.6, 2.6, 3.5, 2.5, 2.5, 3.0);
  const float PHOTO[11] = float[](0.45, 0.4, 0.3, 0.3, 0.0, 0.45, 0.45, 0.5, 0.4, 0.45, 0.2);
  const vec3 L = normalize(vec3(-0.55, -0.55, 0.62));      // x east, y south, z up: a north-west sun

  float hash(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
  float noise(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
    return mix(mix(hash(i), hash(i+vec2(1,0)), f.x), mix(hash(i+vec2(0,1)), hash(i+vec2(1,1)), f.x), f.y); }
  float fbm(vec2 p){ return noise(p)*0.55 + noise(p*2.13)*0.3 + noise(p*4.41)*0.15; }

  vec4 info(vec2 p){ return texture(uData, p / uRes); }
  int mat(vec2 p){ return int(info(p).r * 255.0 / 16.0 + 0.5); }
  float height(vec2 p){ return info(p).g * 25.5; }
  vec3 appAt(vec2 p){ return texture(uApp, p / uRes).rgb; }

  float shadow(vec2 p, float h){
    vec2 dir = normalize(L.xy); float rise = L.z / length(L.xy);
    float s = 0.0;
    for (int i = 1; i <= 100; i++) {
      float d = max(float(i), (0.06 * float(i) + 0.0025 * float(i * i)) / uMpp);   // fine near, coarse far
      s = max(s, smoothstep(0.08, 0.7, height(p + dir*d) - h - d*uMpp*rise));
    }
    return s;
  }
  float occlusion(vec2 p, float h){
    float o = 0.0;
    for (int i = 0; i < 16; i++) {
      float a = float(i) * 2.39996, r = (0.3 + float(i) * 0.2) / uMpp;
      o += clamp((height(p + vec2(cos(a), sin(a))*r) - h) / 2.5, 0.0, 1.0);
    }
    return 1.0 - 0.75 * o / 16.0;
  }

  void main(){
    vec2 p = vec2(gl_FragCoord.x, uRes.y - gl_FragCoord.y);
    vec2 w = uOrigin + p * uMpp;                            // metres
    // blended edge pixels carry no real material: borrow the neighbour's
    for (int i = 0; i < 8; i++) {
      float v = info(p).r * 255.0 / 16.0;
      if (abs(v - floor(v + 0.5)) < 0.04) break;
      p += vec2(i < 4 ? 1.0 : -1.0, (i % 2) == 0 ? 1.0 : 0.0);
    }
    // a sliver unlike what is on both sides of it is an edge blend too
    for (int i = 0; i < 2; i++) {
      vec2 d = i == 0 ? vec2(2.0, 0.0) : vec2(0.0, 2.0);
      int c = mat(p);
      if (mat(p - d) != c && mat(p + d) != c) p -= d;
    }
    w = uOrigin + p * uMpp;
    int id = clamp(mat(p), 1, 12); int k = min(id - 1, 10);
    float h = height(p);
    vec3 app = appAt(p);
    vec3 col; vec3 n = vec3(0.0, 0.0, 1.0);

    if (id == 5) {                                          // water
      float land = 0.0, near = 0.0;
      for (int i = 0; i < 36; i++) {
        float a = float(i) * 2.39996, r = (0.6 + float(i) * 0.36);
        float dry = mat(p + vec2(cos(a), sin(a)) * r / uMpp) == 5 ? 0.0 : 1.0;
        land += dry / (1.0 + float(i) * 0.12); if (i < 8) near += dry;
      }
      float shallow = clamp(land * 0.3, 0.0, 1.0);
      vec2 q = w * 0.55; float e = 0.15;
      vec2 g = vec2(fbm(q + vec2(e,0)) - fbm(q - vec2(e,0)), fbm(q + vec2(0,e)) - fbm(q - vec2(0,e)));
      vec2 q2 = w * vec2(1.7, 2.3) + 11.0;
      g += 0.5 * vec2(fbm(q2 + vec2(e,0)) - fbm(q2 - vec2(e,0)), fbm(q2 + vec2(0,e)) - fbm(q2 - vec2(0,e)));
      n = normalize(vec3(-g * 1.4, 1.0));
      vec3 bed = pow(texture(uDiff, vec3((w + n.xy * 1.2) / SIZE[4], 4.0)).rgb, vec3(2.2));
      vec3 deep = mix(vec3(0.004, 0.035, 0.07), pow(app, vec3(2.2)) * 0.45, 0.45);
      col = mix(deep, bed * vec3(0.25, 0.75, 0.68), pow(shallow, 1.4) * 0.85);
      // sky and drifting cloud in the surface
      vec2 sk = w * 0.022 + n.xy * 1.6;
      vec3 sky = mix(vec3(0.12, 0.3, 0.62), vec3(0.85, 0.9, 0.98), smoothstep(0.45, 0.72, fbm(sk)));
      float far = smoothstep(0.12, 0.6, uMpp);             // from high up the ripples and clouds flatten out
      sky = mix(sky, vec3(0.22, 0.4, 0.68), far);
      col = mix(col, sky, (0.1 + 0.55 * clamp(length(n.xy) * 0.9, 0.0, 0.5)) * (1.0 - 0.75 * far));
      // banks and buildings mirrored just south of themselves
      for (int i = 3; i <= 40; i++) {
        vec2 r = p + vec2(n.x * 3.0, -float(i) * 0.19) / uMpp;
        if (mat(r) != 5 && height(r) > 0.8) {
          col = mix(col, pow(appAt(r), vec3(2.2)) * 0.45, 0.6 * (1.0 - float(i) / 42.0)); break;
        }
      }
      vec3 half_ = normalize(L + vec3(0, 0, 1));
      col += vec3(1.0, 0.92, 0.72) * pow(max(dot(n, half_), 0.0), 90.0) * 0.35 * (1.0 - 0.8 * far);
      col *= 1.0 - 0.45 * shadow(p, 0.0);
      float foam = smoothstep(0.25, 0.75, near / 8.0 + (fbm(w * 1.8) - 0.5) * 0.9);
      col = mix(col, vec3(0.75, 0.8, 0.78), foam * 0.6);
    } else {
      float dirv = info(p).b;
      float a = dirv > 0.0 ? (dirv * 255.0 - 1.0) / 254.0 * 6.28318 : 0.0;
      bool roof = id >= 6 && id <= 9 && dirv > 0.0;
      vec2 V = roof ? vec2(cos(a), sin(a)) : vec2(-sin(a), cos(a));   // down the slope / across the rows
      vec2 U = vec2(V.y, -V.x);
      vec2 uv = vec2(dot(w, U), dot(w, V)) / SIZE[k];
      vec3 t = texture(uDiff, vec3(uv, float(k))).rgb;
      vec3 mean = textureLod(uDiff, vec3(0.5, 0.5, float(k)), 12.0).rgb;
      vec3 base = mix(app * clamp(t / max(mean, vec3(0.05)), 0.45, 1.7), t * (0.55 + 0.9 * dot(app, vec3(0.3, 0.6, 0.1))), PHOTO[k]);
      if (id == 1 || id == 4) base *= 0.82 + 0.36 * fbm(w * 0.09);
      if (id == 9) base *= 1.3;                             // planks and shingles photograph dark
      if (id == 12) base = app;
      if (roof) n = normalize(vec3(V * 0.62, 0.78));
      else {                                                // every solid rounds off with its own height
        float o = max(1.5, 0.35 / uMpp);
        float dx = height(p + vec2(o,0)) - height(p - vec2(o,0)), dy = height(p + vec2(0,o)) - height(p - vec2(0,o));
        n = normalize(vec3(-dx, -dy, 2.4 * o * uMpp));
      }
      vec3 tn = texture(uNor, vec3(uv, float(k))).rgb * 2.0 - 1.0;
      float bump = id == 12 ? 0.0 : (id == 11 ? 1.6 : (id == 1 ? 0.8 : 1.1));
      n = normalize(n + vec3(U * tn.x - V * tn.y, 0.0) * bump);
      if (id == 11) {                                       // clumps of leaves
        vec2 c = w * 2.1; float e = 0.2;
        n = normalize(n + vec3(noise(c - vec2(e,0)) - noise(c + vec2(e,0)), noise(c - vec2(0,e)) - noise(c + vec2(0,e)), 0.0) * 2.2);
        base *= 0.7 + 0.6 * noise(w * 1.6);
      }
      float sun = max(dot(n, L), 0.0) * (1.0 - shadow(p, h));
      col = pow(base, vec3(2.2)) * (vec3(1.0, 0.88, 0.68) * sun * 1.3 + vec3(0.42, 0.55, 0.85) * 0.5 * occlusion(p, h));
    }
    col = col * 1.05 / (1.0 + col * 0.1);
    col = pow(clamp(col, 0.0, 1.0), vec3(1.0 / 2.2));
    col = mix(col, col*col*(3.0 - 2.0*col), 0.45);          // contrast
    frag = vec4(col, 1.0);
  }`;

  const prog = gl.createProgram();
  for (const [type, src] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) {
    const s = gl.createShader(type);
    gl.shaderSource(s, src); gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
    gl.attachShader(prog, s);
  }
  gl.linkProgram(prog); gl.useProgram(prog);
  ['uApp', 'uData', 'uDiff', 'uNor'].forEach((n, i) => gl.uniform1i(gl.getUniformLocation(prog, n), i));
  const at = n => gl.getUniformLocation(prog, n);
  const uRes = at('uRes'), uOrigin = at('uOrigin'), uMpp = at('uMpp');
  window.hdLight.draw = (app, data, labels, mpp, x0, y0) => {
    const W = app.width, H = app.height;
    out.width = text.width = W; out.height = text.height = H;
    const t = text.getContext('2d');
    t.shadowColor = '#efe8d8'; t.shadowBlur = 4 * W / innerWidth;
    for (let i = 0; i < 9; i++) t.drawImage(labels, 0, 0);     // the halo builds up
    t.shadowBlur = 0; t.drawImage(labels, 0, 0);
    flat(0, app, gl.LINEAR);
    flat(1, data, gl.NEAREST);
    gl.uniform2f(uRes, W, H);
    gl.uniform2f(uOrigin, x0, y0);
    gl.uniform1f(uMpp, mpp);
    gl.viewport(0, 0, W, H);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    gl.finish();
    window.hdFrames = (window.hdFrames || 0) + 1;      // for screenshot scripts
  };
};

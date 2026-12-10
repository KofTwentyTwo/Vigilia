#include <metal_stdlib>
#include "ShaderTypes.h"

using namespace metal;

// ---------------------------------------------------------------------------
// SHARED NOISE, PBR MICROFACET BRDF & ANALYTICAL NIGHT ENVIRONMENT HELPERS
// ---------------------------------------------------------------------------
constant float kPi = 3.14159265359f;

inline float hash21(float2 p) {
   p = fract(p * float2(123.34f, 456.21f));
   p += dot(p, p + 45.32f);
   return fract(p.x * p.y);
}

inline float hash12(float2 p) {
   float3 p3 = fract(float3(p.x, p.y, p.x) * 0.1031f);
   p3 += dot(p3, p3.yzx + 33.33f);
   return fract((p3.x + p3.y) * p3.z);
}

inline float hash13(float3 p3) {
   p3 = fract(p3 * 0.1031f);
   p3 += dot(p3, p3.zyx + 31.32f);
   return fract((p3.x + p3.y) * p3.z);
}

inline float valueNoise(float2 p) {
   float2 i = floor(p);
   float2 f = fract(p);
   f = f * f * (3.0f - 2.0f * f);
   return mix(
      mix(hash21(i), hash21(i + float2(1.0f, 0.0f)), f.x),
      mix(hash21(i + float2(0.0f, 1.0f)), hash21(i + float2(1.0f, 1.0f)), f.x),
      f.y
   );
}

inline float fbmSky(float2 p) {
   float v = 0.0f;
   float a = 0.5f;
   float2x2 rot = float2x2(0.80f, -0.60f, 0.60f, 0.80f);
   for (int i = 0; i < 5; i++) {
      v += a * valueNoise(p);
      p = rot * p * 2.04f;
      a *= 0.5f;
   }
   return v;
}

inline float fbm4(float2 p) {
   float v = 0.0f;
   float a = 0.5f;
   for (int i = 0; i < 4; i++) {
      v += a * valueNoise(p);
      p *= 2.05f;
      a *= 0.5f;
   }
   return v;
}

inline float fbm3(float2 p) {
   float v = 0.0f;
   float a = 0.5f;
   float2x2 rot = float2x2(0.80f, -0.60f, 0.60f, 0.80f);
   for (int i = 0; i < 3; i++) {
      v += a * valueNoise(p);
      p = rot * p * 2.03f;
      a *= 0.5f;
   }
   return v;
}

inline float3 safeNormalize(float3 v, float3 fallback) {
   float len = length(v);
   return len > 1e-5f ? (v / len) : fallback;
}

// Cook-Torrance GGX PBR primitives
inline float distributionGGX(float NdotH, float roughness) {
   float a = roughness * roughness;
   float a2 = a * a;
   float denom = (NdotH * NdotH) * (a2 - 1.0f) + 1.0f;
   return a2 / max(kPi * denom * denom, 1e-5f);
}

inline float geometrySchlickGGX(float NdotX, float roughness) {
   float r = roughness + 1.0f;
   float k = (r * r) * 0.125f;
   return NdotX / max(NdotX * (1.0f - k) + k, 1e-5f);
}

inline float geometrySmith(float NdotV, float NdotL, float roughness) {
   return geometrySchlickGGX(NdotV, roughness) * geometrySchlickGGX(NdotL, roughness);
}

inline float3 fresnelSchlick(float cosTheta, float3 F0) {
   float t = clamp(1.0f - cosTheta, 0.0f, 1.0f);
   float t2 = t * t;
   return F0 + (1.0f - F0) * (t2 * t2 * t);
}

inline float3 fresnelSchlickRoughness(float cosTheta, float3 F0, float roughness) {
   float t = clamp(1.0f - cosTheta, 0.0f, 1.0f);
   float t2 = t * t;
   float3 maxSpec = max(float3(1.0f - roughness), F0);
   return F0 + (maxSpec - F0) * (t2 * t2 * t);
}

inline float3 sanitizeHdr(float3 c, float maxVal) {
   if (any(isnan(c)) || any(isinf(c))) {
      return float3(0.0f);
   }
   return clamp(c, float3(0.0f), float3(maxVal));
}

inline float3 cookTorranceDirect(
   float3 N,
   float3 V,
   float3 L,
   float3 radiance,
   float3 albedo,
   float metallic,
   float roughness,
   float3 F0
) {
   float NdotL = max(dot(N, L), 0.0f);
   if (NdotL <= 1e-4f) {
      return float3(0.0f);
   }
   float NdotV = max(dot(N, V), 0.002f);
   float3 H = safeNormalize(V + L, N);
   float NdotH = max(dot(N, H), 0.0f);
   float HdotV = max(dot(H, V), 0.0f);

   float effRough = max(roughness, 0.16f);
   float D = distributionGGX(NdotH, effRough);
   float G = geometrySmith(NdotV, NdotL, effRough);
   float3 F = fresnelSchlick(HdotV, F0);

   float3 specular = min((D * G * F) / max(4.0f * NdotV * NdotL, 1e-4f), float3(1.6f));
   float3 kD = (1.0f - F) * (1.0f - metallic);
   float3 diffuse = kD * albedo / kPi;
   return (diffuse + specular) * radiance * NdotL;
}

// Analytical night-city IBL environment map for glass curtain walls, brushed titanium & wet plaza
inline float3 sampleNightEnv(float3 R, float roughness, constant MetropolisFrameUniforms &u) {
   float time = u.cameraPosAndTime.w;
   float night = u.flags.z;
   float bottleneck = clamp(u.flags.w, 0.0f, 1.35f);
   float sharp = clamp(1.0f - roughness * 1.15f, 0.0f, 1.0f);

   float elev = clamp(R.y, 0.0f, 1.0f);
   float horiz = pow(max(1.0f - abs(R.y), 0.0f), mix(2.2f, 4.4f, sharp));
   float3 skyCol = mix(u.skyZenithAndPadding.xyz, u.skyHorizonAndPadding.xyz * 1.45f, horiz);

   float az = atan2(R.x, -R.z);
   float centerGlow = exp(-pow(az * 2.1f, 2.0f));
   float westGlow = exp(-pow((az + 0.56f) * 3.1f, 2.0f)) * bottleneck;
   float eastGlow = exp(-pow((az - 0.52f) * 3.2f, 2.0f));

   // Storm cloud deck reflection in upper hemisphere
   if (R.y > -0.04f) {
      float2 cloudUv = R.xz / (max(R.y, 0.0f) + 0.24f) * 1.35f + float2(time * 0.008f, -time * 0.004f);
      float c = fbm3(cloudUv * 1.25f);
      float cloudMask = smoothstep(0.30f, 0.80f, c) * smoothstep(-0.02f, 0.20f, R.y) * (1.0f - elev * 0.60f);
      float3 cloudLight = u.skyHorizonAndPadding.xyz * 1.55f
         + u.primaryAndPadding.xyz * (0.075f * centerGlow)
         + u.crimsonAndPadding.xyz * (0.11f * westGlow)
         + u.secondaryAndPadding.xyz * (0.048f * eastGlow);
      skyCol += cloudLight * cloudMask * mix(0.32f, 0.88f, sharp);
   }

   // Horizon city skyline bokeh band
   float skylineBand = exp(-pow((R.y + 0.02f) * mix(5.5f, 16.0f, sharp), 2.0f));
   float skylineRipple = 0.55f + 0.45f * valueNoise(float2(az * 14.0f, R.y * 12.0f));
   float3 cityGlow = u.skyHorizonAndPadding.xyz * 1.10f
      + float3(0.45f, 0.36f, 0.24f) * 0.14f * skylineRipple
      + u.primaryAndPadding.xyz * (0.14f * centerGlow + 0.045f)
      + u.crimsonAndPadding.xyz * (0.24f * westGlow)
      + u.secondaryAndPadding.xyz * (0.085f * eastGlow);
   skyCol += cityGlow * skylineBand * mix(0.45f, 1.15f, sharp);

   // Lower hemisphere reflected elevated fiber expressways & distant street glow
   if (R.y < 0.05f) {
      float below = clamp(-R.y, 0.0f, 1.0f);
      float hwyBandA = exp(-pow((R.y + 0.13f) * mix(7.0f, 22.0f, sharp), 2.0f));
      float hwyBandB = exp(-pow((R.y + 0.24f) * mix(6.0f, 18.0f, sharp), 2.0f));
      float streak = 0.50f + 0.50f * sin(az * 16.0f + time * 0.4f);
      float3 hwyRefl = mix(u.primaryAndPadding.xyz, u.brightAndPadding.xyz, 0.35f) * hwyBandA * (0.22f + 0.18f * streak)
         + mix(u.amberAndPadding.xyz, u.secondaryAndPadding.xyz, 0.50f) * hwyBandB * 0.14f
         + u.crimsonAndPadding.xyz * westGlow * hwyBandA * 0.26f;
      float3 darkGround = mix(u.floorBaseAndPadding.xyz * 2.2f, u.skyZenithAndPadding.xyz, 0.35f);
      skyCol = mix(skyCol, darkGround, smoothstep(0.02f, 0.32f, below)) + hwyRefl * sharp;
   }

   // Subtle cool moonlight upper-sky rim highlight
   float3 moonDir = normalize(float3(0.32f, 0.68f, 0.66f));
   float moonGlint = pow(max(dot(R, moonDir), 0.0f), mix(6.0f, 64.0f, sharp));
   skyCol += (u.skyHorizonAndPadding.xyz * 2.4f + float3(0.14f, 0.19f, 0.26f)) * moonGlint * mix(0.20f, 0.65f, sharp);

   return skyCol * (1.0f - night * 0.26f);
}

// Fine architectural PCB micro-trace etched into wet basalt/obsidian plaza
inline float pcbMicroTrace(float2 p, float aaWidth) {
   float2 cell = floor(p);
   float2 f = fract(p) - 0.5f;
   float r = hash21(cell);
   float d = 1.0f;
   if (r < 0.38f) {
      d = min(abs(f.x), abs(f.y));
   } else if (r < 0.69f) {
      d = abs(f.x + f.y) * 0.70710678f;
   } else {
      d = abs(f.x - f.y) * 0.70710678f;
   }
   float edge = max(0.012f, aaWidth * 0.75f);
   float line = smoothstep(0.028f + edge, 0.008f, d);
   float pad = smoothstep(0.068f + edge, 0.036f, length(f)) * step(0.80f, r);
   return max(line, pad);
}

// True 3D raycasted interior mapping behind every smoked curtain-wall glass pane
// Strictly fwidth-antialiased with zero per-pixel hash noise so distant facades never flicker.
inline float3 evalInteriorRoom(
   float2 f,
   float2 cell,
   float2 paneFw,
   float bldId,
   float role,
   float hNorm,
   float wy,
   float3 V,
   float3 N,
   float3 T,
   float3 B,
   float time,
   float spike,
   float bottleneck,
   constant MetropolisFrameUniforms &u
) {
   // Transform view ray going INTO the room into tangent-space room coordinates
   float3 rdWorld = -V;
   float3 rd = float3(
      dot(rdWorld, T),
      dot(rdWorld, B),
      max(dot(rdWorld, -N), 0.06f)
   );

   // Coherent floor + suite + per-room occupancy (~25-35% lit overall with realistic clustering)
   float floorRnd = hash12(float2(cell.y, bldId * 1.37f));
   float suiteRnd = hash12(float2(floor(cell.x * 0.30f), cell.y + bldId * 3.17f));
   float roomRnd = hash13(float3(cell, bldId * 0.73f));
   float roomRnd2 = hash13(float3(cell + float2(17.3f, 9.1f), bldId * 1.19f));

   float roomDepth = 0.72f + 0.58f * roomRnd2;

   // Analytical 5-plane ray-box intersection inside unit cell x,y in [0,1], z in [0, roomDepth]
   float safeRx = abs(rd.x) < 1e-4f ? (rd.x >= 0.0f ? 1e-4f : -1e-4f) : rd.x;
   float safeRy = abs(rd.y) < 1e-4f ? (rd.y >= 0.0f ? 1e-4f : -1e-4f) : rd.y;

   float tX = (rd.x > 0.0f ? (1.0f - f.x) : -f.x) / safeRx;
   float tY = (rd.y > 0.0f ? (1.0f - f.y) : -f.y) / safeRy;
   float tZ = roomDepth / rd.z;

   float tHit = max(0.0f, min(min(tX, tY), tZ));
   float3 hitPos = clamp(float3(f.x, f.y, 0.0f) + rd * tHit, float3(0.0f, 0.0f, 0.0f), float3(1.0f, 1.0f, roomDepth));
   float depthAtten = exp(-hitPos.z * 0.78f);

   // Band-limiting factors derived from screen-space window derivatives
   float maxPaneFw = max(paneFw.x, paneFw.y);
   float roomDetail = 1.0f - smoothstep(0.10f, 0.38f, maxPaneFw);
   float blindDetail = 1.0f - smoothstep(0.015f, 0.085f, paneFw.y);
   float edgeAA = clamp(maxPaneFw * 1.15f, 0.015f, 0.30f);

   // Realistic ~26-34% lit occupancy with floor & suite clustering
   float baseLitThreshold = (role > 0.5f && role < 4.5f) ? 0.54f : 0.62f;
   float suiteLit = step(0.40f, floorRnd) * step(0.42f, suiteRnd) * step(baseLitThreshold - 0.14f * suiteRnd, roomRnd);
   float strayOffice = step(0.84f, roomRnd) * step(0.25f, floorRnd);
   float isLit = clamp(max(suiteLit, strayOffice), 0.0f, 1.0f);

   // Natural architectural night-office palette (warm tungsten + neutral white + cool architectural LED)
   float3 warmTungsten = float3(1.00f, 0.76f, 0.46f);
   float3 neutralLED = float3(0.95f, 0.89f, 0.79f);
   float3 coolArchLED = float3(0.76f, 0.87f, 0.99f);
   float3 serverCool = mix(coolArchLED, u.primaryAndPadding.xyz, 0.34f);

   float3 lightCol = warmTungsten;
   if (roomRnd2 < 0.34f) {
      lightCol = warmTungsten;
   } else if (roomRnd2 < 0.68f) {
      lightCol = neutralLED;
   } else if (roomRnd2 < 0.88f) {
      lightCol = coolArchLED;
   } else {
      lightCol = serverCool;
   }

   float roomIntensity = mix(0.45f, 1.05f, roomRnd);

   // Hero architectural lighting accents (photorealistic interior mood, never flat neon blocks)
   if (role > 0.5f && role < 1.5f) {
      // Workstation flagship: grand illuminated lower glass atrium + modern cool/warm executive floors
      float lobbyZone = exp(-wy * 0.085f);
      isLit = max(isLit, smoothstep(0.18f, 0.62f, lobbyZone));
      lightCol = mix(lightCol, mix(coolArchLED, u.brightAndPadding.xyz, 0.28f), 0.44f + 0.32f * lobbyZone);
      roomIntensity *= (0.92f + 0.48f * lobbyZone);
   } else if (role > 1.5f && role < 2.5f) {
      // Dark Horse: ONLY radiates molten thermal core when actively loaded/bottlenecked;
      // in t3_linked_no_telemetry calm standby (bottleneck ~ 0), stays a calm dark-glass skyscraper!
      float activeHeat = smoothstep(0.12f, 0.75f, bottleneck + spike * 0.85f);
      float coreBand = exp(-pow((hNorm - 0.50f) * 2.6f, 2.0f));
      float throb = 1.0f + 0.14f * sin(time * 3.4f - wy * 0.16f) + spike * 0.35f;
      float3 thermalCol = mix(u.crimsonAndPadding.xyz, float3(1.0f, 0.30f, 0.06f), clamp(coreBand * 0.55f + roomRnd2 * 0.25f, 0.0f, 1.0f));
      lightCol = mix(lightCol, thermalCol, activeHeat * (0.42f + 0.52f * coreBand));
      isLit = mix(isLit * 0.82f, max(isLit, smoothstep(0.28f, 0.42f, coreBand * (0.55f + 0.45f * floorRnd))), activeHeat);
      roomIntensity *= mix(0.76f, (0.95f + 0.85f * coreBand) * throb, activeHeat);
   } else if (role > 2.5f && role < 3.5f) {
      // Grogu: calm architectural emerald-slate technical suites
      float lobbyZone = exp(-wy * 0.10f);
      lightCol = mix(lightCol, mix(coolArchLED, u.secondaryAndPadding.xyz, 0.28f), 0.32f + 0.25f * lobbyZone);
      roomIntensity *= (0.86f + 0.32f * lobbyZone);
   } else if (role > 3.5f && role < 4.5f) {
      // Lore: warm executive tungsten + architectural amber gateway atrium
      float lobbyZone = exp(-wy * 0.10f);
      lightCol = mix(lightCol, mix(warmTungsten, u.amberAndPadding.xyz, 0.30f), 0.38f + 0.22f * lobbyZone);
      roomIntensity *= (0.88f + 0.30f * lobbyZone);
   } else {
      // City towers: subtle ground-floor lobby warmth on taller towers
      float lobbyWarmth = exp(-wy * 0.26f) * step(0.35f, hash12(float2(bldId, 4.7f)));
      isLit = max(isLit, lobbyWarmth * 0.72f);
      lightCol = mix(lightCol, warmTungsten, lobbyWarmth * 0.65f);
   }

   // Shade the 5 hit interior room planes smoothly with zero high-frequency hash flicker
   float3 roomCol = float3(0.0f);
   float3 wallAlbedo = mix(float3(0.14f, 0.15f, 0.17f), float3(0.22f, 0.20f, 0.18f), roomRnd);
   float3 unlitAmbient = float3(0.014f, 0.018f, 0.024f) * (0.45f + 0.55f * depthAtten);

   if (tY <= tX && tY <= tZ) {
      if (rd.y > 0.0f) {
         // CEILING: smooth recessed architectural linear LED light troughs
         float fx = fract(hitPos.x * 2.0f);
         float fz = fract(hitPos.z * 2.2f);
         float troughX = smoothstep(0.16f - edgeAA, 0.28f + edgeAA, fx) * smoothstep(0.84f + edgeAA, 0.72f - edgeAA, fx);
         float troughZ = smoothstep(0.12f - edgeAA, 0.24f + edgeAA, fz) * smoothstep(0.88f + edgeAA, 0.76f - edgeAA, fz);
         float fixture = mix(0.32f, troughX * troughZ, roomDetail);
         float ceilingBase = 0.24f * depthAtten;
         roomCol = mix(unlitAmbient * 0.8f, lightCol * (ceilingBase + fixture * 1.45f * depthAtten) * roomIntensity, isLit);
      } else {
         // FLOOR: dark slate/carpet catching soft overhead bounce + smooth desk silhouette
         float deskX = smoothstep(0.24f, 0.32f, hitPos.x) * smoothstep(0.78f, 0.70f, hitPos.x);
         float deskZ = smoothstep(0.20f, 0.28f, hitPos.z) * smoothstep(0.70f, 0.62f, hitPos.z);
         float deskMask = deskX * deskZ * roomDetail;
         float floorBounce = (0.34f - 0.14f * deskMask) * depthAtten;
         roomCol = mix(unlitAmbient * 0.55f, wallAlbedo * lightCol * floorBounce * 1.75f * roomIntensity, isLit);
      }
   } else if (tX < tY && tX <= tZ) {
      // SIDE WALLS: smooth top-down light falloff from ceiling troffers + filtered wall panel seam
      float vGrad = mix(0.24f, 0.88f, pow(clamp(hitPos.y, 0.0f, 1.0f), 0.75f));
      float seam = 1.0f - 0.16f * roomDetail * smoothstep(0.90f, 0.99f, fract(hitPos.z * 2.4f));
      roomCol = mix(unlitAmbient * 0.75f, wallAlbedo * lightCol * vGrad * seam * 1.95f * depthAtten * roomIntensity, isLit);
   } else {
      // BACK WALL: smooth architectural partition / shelf silhouettes (zero per-pixel static dots)
      float vGrad = mix(0.28f, 0.92f, pow(clamp(hitPos.y, 0.0f, 1.0f), 0.80f));
      float colIdx = floor(hitPos.x * 3.0f);
      float rackRnd = hash13(float3(cell, colIdx + bldId * 0.31f));
      float colF = fract(hitPos.x * 3.0f);
      float colMask = smoothstep(0.06f, 0.16f + edgeAA, colF) * smoothstep(0.94f, 0.84f - edgeAA, colF);
      float heightMask = smoothstep(0.82f + edgeAA, 0.70f - edgeAA, hitPos.y);
      float rackSilhouette = step(0.42f, rackRnd) * colMask * heightMask * roomDetail;
      float rackShade = mix(1.0f, 0.42f, rackSilhouette);

      float3 litWall = wallAlbedo * lightCol * vGrad * rackShade * 2.05f * depthAtten * roomIntensity;
      roomCol = mix(unlitAmbient * rackShade, litWall, isLit);
   }

   // Smoothly filter interior details into coherent average room radiance at long distance
   float3 avgRoomRadiance = mix(unlitAmbient * 0.75f, wallAlbedo * lightCol * 1.18f * roomIntensity, isLit);
   roomCol = mix(avgRoomRadiance, roomCol, roomDetail);

   // Smooth fwidth-antialiased top roller blinds / horizontal architectural louvers
   float blindDrop = mix(0.64f, 1.06f, hash13(float3(cell + float2(3.7f, 11.2f), bldId)));
   float blindEdge = clamp(paneFw.y * 1.25f, 0.012f, 0.18f);
   float blindMask = smoothstep(blindDrop - blindEdge, blindDrop + blindEdge, f.y);
   if (blindMask > 0.001f) {
      float slat = 0.84f + 0.16f * sin(f.y * 34.0f) * blindDetail;
      float3 blindCol = mix(float3(0.020f, 0.024f, 0.030f), lightCol * 0.22f * roomIntensity, isLit);
      roomCol = mix(roomCol, mix(roomCol * 0.18f, blindCol * slat, 0.86f), blindMask);
   }

   // Subtle top-of-window slab shadow (spandrel overhang darkening top edge of pane)
   float topShadow = smoothstep(1.0f, 0.86f, f.y);
   roomCol *= mix(0.64f, 1.0f, topShadow);

   return roomCol;
}

inline float3 acesFilmic(float3 x) {
   const float a = 2.51f;
   const float b = 0.03f;
   const float c = 2.43f;
   const float d = 0.59f;
   const float e = 0.14f;
   return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0f, 1.0f);
}

// ---------------------------------------------------------------------------
// 1. FULLSCREEN TRIANGLE & PITCH-OBSIDIAN NIGHT SKY DOME (ZERO LIGHTNING)
// ---------------------------------------------------------------------------
struct FullscreenOut {
   float4 position [[position]];
   float2 uv;
};

vertex FullscreenOut skyVertex(uint vid [[vertex_id]]) {
   FullscreenOut out;
   float2 uv = float2(float((vid & 1u) * 2u), float((vid >> 1u) * 2u));
   out.uv = uv;
   out.position = float4(uv.x * 2.0f - 1.0f, 1.0f - uv.y * 2.0f, 0.9999f, 1.0f);
   return out;
}

fragment float4 skyFragment(
   FullscreenOut in [[stage_in]],
   constant MetropolisFrameUniforms &u [[buffer(0)]]
) {
   float2 ndc = float2(in.uv.x * 2.0f - 1.0f, 1.0f - in.uv.y * 2.0f);
   float4 nearH = u.invViewProjection * float4(ndc, 0.0f, 1.0f);
   float4 farH = u.invViewProjection * float4(ndc, 1.0f, 1.0f);
   float3 wNear = nearH.xyz / max(abs(nearH.w), 1e-5f);
   float3 wFar = farH.xyz / max(abs(farH.w), 1e-5f);
   float3 rd = safeNormalize(wFar - wNear, float3(0.0f, 0.0f, -1.0f));
   if (u.flags.x < 0.0f) {
      rd.y = abs(rd.y);
   }

   float time = u.cameraPosAndTime.w;
   float night = u.flags.z;
   float bottleneck = clamp(u.flags.w, 0.0f, 1.35f);
   float elev = clamp(rd.y, 0.0f, 1.0f);
   float horiz = pow(1.0f - elev, 3.2f);
   float3 col = mix(u.skyZenithAndPadding.xyz, u.skyHorizonAndPadding.xyz, horiz);

   float2 cloudUv = rd.xz / (rd.y + 0.22f) * 1.45f + float2(time * 0.008f, -time * 0.004f);
   float c1 = fbmSky(cloudUv * 1.15f);
   float c2 = fbmSky(cloudUv * 2.4f - float2(time * 0.012f, 0.0f));
   float cloudMask = smoothstep(0.32f, 0.82f, c1 * 0.72f + c2 * 0.35f)
      * smoothstep(0.0f, 0.22f, elev)
      * (1.0f - elev * 0.65f);

   float az = atan2(rd.x, -rd.z);
   float centerGlow = exp(-pow(az * 2.4f, 2.0f)) * exp(-elev * 5.0f);
   float westGlow = exp(-pow((az + 0.52f) * 3.8f, 2.0f)) * exp(-elev * 6.5f) * bottleneck;
   float eastGlow = exp(-pow((az - 0.50f) * 3.8f, 2.0f)) * exp(-elev * 6.8f);

   float3 cloudTint = u.skyHorizonAndPadding.xyz * 1.35f
      + u.primaryAndPadding.xyz * (0.048f * centerGlow)
      + u.crimsonAndPadding.xyz * (0.055f * westGlow)
      + u.secondaryAndPadding.xyz * (0.032f * eastGlow);

   col += cloudTint * cloudMask * 0.72f;
   float mistBand = exp(-elev * 11.0f);
   col += (u.skyHorizonAndPadding.xyz * 0.38f
      + u.primaryAndPadding.xyz * 0.022f * centerGlow
      + u.crimsonAndPadding.xyz * 0.030f * westGlow) * mistBand;
   col *= (1.0f - night * 0.28f);

   return float4(col, 1.0f);
}

// ---------------------------------------------------------------------------
// 2. AAA PBR ARCHITECTURAL SKYSCRAPERS, 3D INTERIOR MAPPING & VIADUCT STEEL
// ---------------------------------------------------------------------------
struct BuildingOut {
   float4 position [[position]];
   float3 worldPos;
   float3 normal;
   float2 uv;
   float4 meta [[flat]]; // bldId, role, towerH, partType (strictly flat — zero ULP perspective drift!)
};

vertex BuildingOut buildingVertex(
   const device CityVertexData *vertices [[buffer(0)]],
   constant MetropolisFrameUniforms &u [[buffer(1)]],
   uint vid [[vertex_id]]
) {
   CityVertexData v = vertices[vid];
   float3 p = v.positionAndBldId.xyz;
   float3 n = v.normalAndRole.xyz;
   if (u.flags.x < 0.0f) {
      p.y = -p.y;
      n.y = -n.y;
   }

   BuildingOut out;
   out.worldPos = p;
   out.normal = safeNormalize(n, float3(0.0f, 1.0f, 0.0f));
   out.uv = v.uvAndTowerMeta.xy;
   out.meta = float4(v.positionAndBldId.w, v.normalAndRole.w, v.uvAndTowerMeta.z, v.uvAndTowerMeta.w);
   out.position = u.viewProjection * float4(p, 1.0f);
   return out;
}

fragment float4 buildingFragment(
   BuildingOut in [[stage_in]],
   constant MetropolisFrameUniforms &u [[buffer(0)]]
) {
   float3 wp = in.worldPos;
   float wy = abs(wp.y);
   float3 N = safeNormalize(in.normal, float3(0.0f, 1.0f, 0.0f));
   bool isMirrorPass = u.flags.x < 0.0f;
   if (isMirrorPass) {
      if (wp.y > 0.0f) {
         discard_fragment();
      }
      N.y = -N.y;
   }

   float3 camPos = u.cameraPosAndTime.xyz;
   float time = u.cameraPosAndTime.w;
   float spike = u.flags.y;
   float night = u.flags.z;
   float bottleneck = clamp(u.flags.w, 0.0f, 1.35f);

   // Un-mirrored world position & physically accurate view vector for both main and reflection passes
   float3 evalPos = float3(wp.x, wy, wp.z);
   float3 rawToCam = camPos - wp;
   float3 V = isMirrorPass
      ? safeNormalize(float3(rawToCam.x, -rawToCam.y, rawToCam.z), float3(0.0f, 0.0f, 1.0f))
      : safeNormalize(rawToCam, float3(0.0f, 0.0f, 1.0f));

   float bldId = in.meta.x;
   float role = in.meta.y;
   float towerH = max(in.meta.z, 1.0f);
   float partType = in.meta.w;
   float hNorm = clamp(wy / towerH, 0.0f, 1.0f);

   bool isViaduct = bldId >= 499.0f;
   bool isWall = abs(N.y) < 0.65f;
   bool isCurtainFacade = (!isViaduct && partType < 0.5f && isWall && role < 4.5f);

   // Orthonormal facade tangent frame matching CityMeshBuilder UV axes
   float3 T = isWall
      ? safeNormalize(cross(float3(0.0f, 1.0f, 0.0f), N), float3(1.0f, 0.0f, 0.0f))
      : float3(1.0f, 0.0f, 0.0f);
   float3 B = safeNormalize(cross(N, T), float3(0.0f, 1.0f, 0.0f));

   // Per-building subtle architectural facade variation (smoked obsidian, charcoal titanium, bronze-slate)
   float bldTintSeed = hash12(float2(bldId, 7.13f));
   float3 titaniumTint = mix(
      u.metalBaseAndPadding.xyz * 1.85f + float3(0.028f, 0.032f, 0.038f),
      u.metalBaseAndPadding.xyz * 1.55f + float3(0.044f, 0.038f, 0.034f),
      bldTintSeed
   );

   // Default PBR material properties (anodized titanium trim / penthouse / roof / lattice)
   float3 albedo = titaniumTint;
   float metallic = 0.85f;
   float roughness = 0.30f;
   float3 F0 = mix(float3(0.04f), albedo, metallic);
   float glassMask = 0.0f;
   float3 shadedN = N;
   float3 interiorRadiance = float3(0.0f);
   float microAO = 1.0f;

   if (isViaduct) {
      // Sleek suspended brushed-titanium & dark smoked-glass optical bus channels (zero concrete slabs or bridge piers)
      bool isDeckUnder = N.y < -0.55f;
      bool isDeckTop = N.y > 0.55f;

      // Band-limited anodized titanium panel joints along channel length (zero distant moire)
      float jointFw = fwidth(in.uv.y * 0.14f);
      float jointDetail = 1.0f - smoothstep(0.12f, 0.42f, jointFw);
      float jointPhase = fract(in.uv.y * 0.14f);
      float jointLine = smoothstep(0.035f + jointFw, 0.008f, min(jointPhase, 1.0f - jointPhase)) * jointDetail;
      float brushDetail = 1.0f - smoothstep(0.06f, 0.25f, max(fwidth(in.uv.y * 4.2f), fwidth(in.uv.x * 18.0f)));
      float brushed = (valueNoise(float2(in.uv.y * 4.2f, in.uv.x * 18.0f)) - 0.5f) * brushDetail;

      if (isDeckTop) {
         // Deep smoked obsidian optical glass channel bed providing razor-crisp dark negative space between laser fibers
         albedo = float3(0.007f, 0.011f, 0.018f);
         metallic = 0.14f;
         roughness = 0.09f;
         microAO = 1.0f - 0.22f * jointLine;
         F0 = float3(0.055f);
      } else if (isDeckUnder) {
         // Sleek dark gunmetal brushed-titanium optical spine underside
         albedo = titaniumTint * 0.62f;
         metallic = 0.90f;
         roughness = 0.24f;
         microAO = 0.72f * (1.0f - 0.24f * jointLine);
         F0 = mix(float3(0.04f), albedo, metallic);
      } else {
         // Slim dark anodized brushed-titanium side fascia & optical guardrail trim
         albedo = titaniumTint * 1.12f;
         metallic = 0.92f;
         roughness = 0.22f;
         microAO = (1.0f - 0.24f * jointLine);
         F0 = mix(float3(0.04f), albedo, metallic);
      }

      shadedN = safeNormalize(N + T * (brushed * 0.035f) + B * (jointLine * 0.04f), N);
   } else if (partType > 3.5f) {
      // Darth unlit weathered structural steel lattice
      float grainFade = 1.0f - smoothstep(0.08f, 0.32f, max(fwidth(in.uv.x * 14.0f), fwidth(in.uv.y * 2.5f)));
      float grain = (valueNoise(in.uv * float2(14.0f, 2.5f)) - 0.5f) * grainFade;
      albedo = float3(0.042f, 0.048f, 0.056f) + u.metalBaseAndPadding.xyz * 0.9f;
      metallic = 0.88f;
      roughness = 0.36f;
      shadedN = safeNormalize(N + B * (grain * 0.05f), N);
      F0 = mix(float3(0.04f), albedo, metallic);
   } else if (isCurtainFacade) {
      // Photorealistic smoked glass curtain wall + band-limited anodized titanium mullions & spandrels
      float floorFreq = (role > 0.5f) ? 0.88f : (0.82f + 0.16f * hash12(float2(bldId, 2.3f)));
      float bayFreq = (role > 0.5f) ? 0.92f : (0.76f + 0.22f * hash12(float2(bldId, 5.1f)));
      float2 grid = float2(in.uv.x * bayFreq, wy * floorFreq);
      float2 cell = floor(grid);
      float2 f = fract(grid);

      // True unfiltered fwidth anti-aliasing prevents distant Moire shimmering & specular flicker
      float2 rawFw = fwidth(grid);
      float maxFw = max(rawFw.x, rawFw.y);
      float gridDetail = 1.0f - smoothstep(0.18f, 0.52f, maxFw);
      float fineDetail = 1.0f - smoothstep(0.05f, 0.22f, maxFw);
      float2 fw = clamp(rawFw * 0.85f, float2(0.004f), float2(0.45f));

      float mullionX = 0.11f;
      float spandrelBot = 0.14f;
      float spandrelTop = 0.86f;

      float gxMask = smoothstep(mullionX - fw.x, mullionX + fw.x, f.x)
         * smoothstep(1.0f - mullionX + fw.x, 1.0f - mullionX - fw.x, f.x);
      float gyMask = smoothstep(spandrelBot - fw.y, spandrelBot + fw.y, f.y)
         * smoothstep(spandrelTop + fw.y, spandrelTop - fw.y, f.y);
      float exactGlass = gxMask * gyMask;
      // Blend toward exact analytical pane area ratio (0.78 * 0.72 = 0.5616) when sub-pixel
      float filteredGlass = mix(0.56f, exactGlass, gridDetail);

      // Smooth fwidth-filtered architectural horizontal cuts (zero jagged stair-step flicker)
      float wyFw = max(0.02f, fwidth(wy));
      float mechPhase = fract((wy + 3.0f) / 18.0f);
      float mechBand = step(14.0f, towerH)
         * smoothstep(0.92f - wyFw * 0.06f, 0.94f + wyFw * 0.06f, mechPhase)
         * (1.0f - smoothstep(0.25f, 0.75f, wyFw / 1.2f));
      float topCapCut = smoothstep(towerH - 0.75f + wyFw, towerH - 0.75f - wyFw, wy);
      float basePlinthCut = smoothstep(0.35f - wyFw, 0.35f + wyFw, wy);

      glassMask = filteredGlass * topCapCut * basePlinthCut * (1.0f - mechBand * 0.85f);

      // Band-limited structural titanium mullions & subtle per-pane glass warpage
      float brushed = (valueNoise(float2(in.uv.x * 24.0f, wy * 3.2f)) - 0.5f) * 0.055f * fineDetail;
      float spandrelLip = (smoothstep(0.16f, 0.04f, abs(f.y - spandrelBot)) - smoothstep(0.16f, 0.04f, abs(f.y - spandrelTop))) * fineDetail;
      float3 metalN = safeNormalize(N + T * brushed + B * (spandrelLip * 0.12f), N);

      float2 paneWarp = float2(
         hash13(float3(cell, bldId * 1.11f)) - 0.5f,
         hash13(float3(cell, bldId * 2.37f)) - 0.5f
      ) * (0.026f * fineDetail);
      float3 glassN = safeNormalize(N + T * paneWarp.x + B * paneWarp.y, N);

      shadedN = safeNormalize(mix(metalN, glassN, glassMask), N);

      // Smoked architectural low-iron glass vs anodized titanium frame + geometric specular AA roughness lift
      float3 smokedGlassAlbedo = float3(0.014f, 0.020f, 0.028f) + u.metalBaseAndPadding.xyz * 0.35f;
      albedo = mix(titaniumTint, smokedGlassAlbedo, glassMask);
      metallic = mix(0.85f, 0.04f, glassMask);
      roughness = clamp(mix(0.30f, 0.08f, glassMask) + (1.0f - gridDetail) * 0.16f, 0.08f, 0.82f);
      F0 = mix(mix(float3(0.04f), titaniumTint, 0.85f), float3(0.05f), glassMask);

      // Spandrel recess & mullion seam AO
      float mullionAO = mix(0.78f, 1.0f, smoothstep(0.0f, 0.16f, min(f.x, 1.0f - f.x)));
      microAO = mix(1.0f, mix(mullionAO, 1.0f, glassMask * 0.65f), gridDetail);

      if (glassMask > 0.01f) {
         float2 roomUv = clamp(
            float2(
               (f.x - mullionX) / max(1.0f - 2.0f * mullionX, 0.1f),
               (f.y - spandrelBot) / max(spandrelTop - spandrelBot, 0.1f)
            ),
            0.002f,
            0.998f
         );
         interiorRadiance = evalInteriorRoom(
            roomUv, cell, rawFw, bldId, role, hNorm, wy,
            V, N, T, B, time, spike, bottleneck, u
         );
      }
   } else if (partType > 0.5f && partType < 1.5f) {
      // Architectural structural pilasters, setbacks, mechanical decks, docking housings & roof slabs
      if (N.y > 0.65f) {
         // Gravel/membrane roof surface with subtle architectural panel seams
         float roofTile = valueNoise(evalPos.xz * 0.85f);
         albedo = titaniumTint * 0.58f + float3(0.012f, 0.014f, 0.018f) * roofTile;
         metallic = 0.28f;
         roughness = 0.68f;
         F0 = float3(0.04f);
      } else {
         // Protruding corner pilasters, structural ribs & docking housings (band-limited brushed anodized titanium)
         float seamFw = fwidth(wy * 0.35f);
         float detailFade = 1.0f - smoothstep(0.08f, 0.32f, max(seamFw, fwidth(in.uv.x * 12.0f)));
         float brushed = (valueNoise(float2(in.uv.x * 20.0f, wy * 3.5f)) - 0.5f) * 0.055f * detailFade;
         float panelSeam = smoothstep(0.94f - seamFw, 0.99f, fract(wy * 0.35f)) * (1.0f - smoothstep(0.15f, 0.45f, seamFw));
         albedo = titaniumTint * (1.10f - 0.20f * panelSeam);
         metallic = 0.86f;
         roughness = clamp(0.28f + (1.0f - detailFade) * 0.10f, 0.28f, 0.65f);
         shadedN = safeNormalize(N + T * brushed + B * (panelSeam * 0.08f), N);
         F0 = mix(float3(0.04f), albedo, metallic);
      }
   } else if (partType > 1.5f && partType < 2.5f) {
      // Tapered rooftop antennas & spires (brushed stainless steel)
      albedo = float3(0.16f, 0.18f, 0.21f);
      metallic = 0.92f;
      roughness = 0.22f;
      F0 = mix(float3(0.04f), albedo, metallic);
   }

   // Street-level canyon AO + vertical corner grounding
   float streetAO = mix(0.28f, 1.0f, smoothstep(0.0f, 20.0f, wy));
   float ao = streetAO * microAO;

   // -------------------------------------------------------------------------
   // COOK-TORRANCE GGX DIRECT LIGHTING + ANALYTICAL NIGHT-CITY IBL REFLECTIONS
   // -------------------------------------------------------------------------
   float NdotV = max(dot(shadedN, V), 1e-4f);
   float3 R = reflect(-V, shadedN);

   // Analytical sky/city IBL specular + hemisphere diffuse ambient
   float3 envSpec = sampleNightEnv(R, roughness, u);
   float3 F_ibl = fresnelSchlickRoughness(NdotV, F0, roughness);
   float3 kD_ibl = (1.0f - F_ibl) * (1.0f - metallic);
   float3 hemiIrradiance = mix(
      u.floorBaseAndPadding.xyz * 2.0f + u.skyZenithAndPadding.xyz * 0.45f,
      u.skyHorizonAndPadding.xyz * 1.15f + float3(0.016f, 0.022f, 0.032f),
      shadedN.y * 0.5f + 0.5f
   );

   float3 col = (kD_ibl * albedo * hemiIrradiance + F_ibl * envSpec * mix(0.95f, 1.38f, glassMask)) * ao;

   // Primary directional moonlight / storm-cloud rim key light
   float3 keyDir = normalize(float3(0.34f, 0.66f, 0.67f));
   float3 keyRad = (u.skyHorizonAndPadding.xyz * 2.1f + float3(0.08f, 0.12f, 0.18f)) * (1.0f - night * 0.24f);
   col += cookTorranceDirect(shadedN, V, keyDir, keyRad, albedo, metallic, roughness, F0) * ao;

   // Subtle cool opposite architectural rim fill
   float3 rimDir = normalize(float3(-0.55f, 0.42f, -0.72f));
   float3 rimRad = (u.skyHorizonAndPadding.xyz * 0.95f + float3(0.03f, 0.05f, 0.09f)) * (1.0f - night * 0.25f);
   col += cookTorranceDirect(shadedN, V, rimDir, rimRad, albedo, metallic, roughness, F0) * ao;

   // Dynamic hero citadel & elevated highway local PBR light spill
   float spillScale = isViaduct ? 0.42f : 1.0f;

   float3 dWS = float3(0.0f, 26.0f, 0.0f) - evalPos;
   float attWS = 1.0f / (1.0f + dot(dWS, dWS) * 0.00055f);
   col += cookTorranceDirect(
      shadedN, V, safeNormalize(dWS, float3(0.0f, 1.0f, 0.0f)),
      u.primaryAndPadding.xyz * (2.6f * attWS * spillScale),
      albedo, metallic, roughness, F0
   );

   if (bottleneck > 0.04f || spike > 0.04f) {
      float3 dDH = float3(-72.0f, 30.0f, -18.0f) - evalPos;
      float attDH = 1.0f / (1.0f + dot(dDH, dDH) * 0.00038f);
      float dhPulse = (1.0f + 0.14f * sin(time * 3.2f) + spike * 0.40f) * clamp(bottleneck + spike * 0.8f, 0.0f, 1.35f);
      col += cookTorranceDirect(
         shadedN, V, safeNormalize(dDH, float3(0.0f, 1.0f, 0.0f)),
         u.crimsonAndPadding.xyz * (4.8f * attDH * dhPulse),
         albedo, metallic, roughness, F0
      );
   }

   float3 dGR = float3(70.0f, 22.0f, -14.0f) - evalPos;
   float attGR = 1.0f / (1.0f + dot(dGR, dGR) * 0.00068f);
   col += cookTorranceDirect(
      shadedN, V, safeNormalize(dGR, float3(0.0f, 1.0f, 0.0f)),
      u.secondaryAndPadding.xyz * (2.2f * attGR * spillScale),
      albedo, metallic, roughness, F0
   );

   // Subtle elevated highway bounce illumination onto nearby towers & viaduct undersides
   float hwyBand = exp(-pow((wy - 19.5f) * 0.11f, 2.0f));
   float hwyProx = exp(-pow((wp.z - 34.0f) * 0.025f, 2.0f)) * 0.65f
      + exp(-pow((wp.x * 0.5f + wp.z - 22.0f) * 0.02f, 2.0f)) * 0.35f;
   float3 hwyBounce = mix(u.primaryAndPadding.xyz, u.secondaryAndPadding.xyz, 0.35f) * hwyBand * hwyProx;
   col += hwyBounce * (albedo * 1.45f + F_ibl * 0.18f) * 0.65f;

   // Physically grounded Fresnel-transmitted 3D interior room illumination through smoked glass
   if (glassMask > 0.01f) {
      float3 glassTransmittance = (1.0f - F_ibl) * float3(0.84f, 0.88f, 0.92f);
      col += interiorRadiance * glassTransmittance * glassMask * (1.0f - night * 0.16f);
   }

   // Subtle recessed architectural light coves, optical docking port apertures & spire aviation tips
   float3 emissive = float3(0.0f);
   if (partType > 2.5f && partType < 3.5f) {
      float coveVignette = 0.58f + 0.42f * clamp(dot(N, V), 0.0f, 1.0f);
      if (role < 1.5f) {
         // Distinguish optical docking port aperture collar (y in 42..46) from recessed vertical atrium light coves
         float isDockAperture = smoothstep(41.8f, 42.3f, wy) * smoothstep(45.8f, 45.3f, wy);
         float pulse = 0.92f + 0.08f * sin(time * 2.0f - wy * 0.08f);
         float3 coveTint = mix(u.primaryAndPadding.xyz, u.brightAndPadding.xyz, 0.42f);
         float coveStrength = mix(0.56f * coveVignette * (0.85f + exp(-wy * 0.07f) * 0.35f), 1.38f, isDockAperture);
         emissive += coveTint * coveStrength * pulse;
      } else if (role < 2.5f) {
         float isDockAperture = smoothstep(33.8f, 34.3f, wy) * smoothstep(37.8f, 37.3f, wy);
         float activeHeat = smoothstep(0.12f, 0.75f, bottleneck + spike * 0.85f);
         float pulse = (1.0f + 0.16f * sin(time * 3.8f - wy * 0.14f) + spike * 0.38f);
         float3 standbyFin = mix(u.skyHorizonAndPadding.xyz * 2.4f, u.brightAndPadding.xyz, 0.32f) * mix(0.30f, 0.95f, isDockAperture);
         float3 hotFin = mix(u.crimsonAndPadding.xyz, float3(1.0f, 0.26f, 0.04f), 0.26f) * mix(1.35f * coveVignette, 1.75f, isDockAperture) * pulse;
         emissive += mix(standbyFin, hotFin, activeHeat);
      } else if (role < 3.5f) {
         float isDockAperture = smoothstep(33.4f, 33.9f, wy) * smoothstep(37.2f, 36.7f, wy);
         emissive += mix(u.secondaryAndPadding.xyz, u.brightAndPadding.xyz, 0.30f) * mix(0.72f * coveVignette, 1.32f, isDockAperture);
      } else {
         float isDockAperture = smoothstep(36.9f, 37.4f, wy) * smoothstep(40.6f, 40.1f, wy);
         emissive += mix(u.amberAndPadding.xyz, u.brightAndPadding.xyz, 0.25f) * mix(0.72f * coveVignette, 1.32f, isDockAperture);
      }
   } else if (partType > 1.5f && partType < 2.5f) {
      // Subtle rooftop antenna aircraft warning tip
      float tip = smoothstep(0.88f, 1.0f, hNorm);
      float3 tipCol = (role > 1.5f && role < 2.5f && (bottleneck > 0.15f || spike > 0.05f))
         ? u.crimsonAndPadding.xyz
         : ((role > 2.5f && role < 3.5f) ? u.secondaryAndPadding.xyz : u.brightAndPadding.xyz);
      emissive += tipCol * tip * 0.58f;
   }

   col += emissive * (1.0f - night * 0.16f);

   // Smooth atmospheric night aerial perspective + low valley mist scattering
   float dist = length(camPos - wp);
   float distFog = 1.0f - exp(-pow(dist * 0.0031f, 1.72f));
   float heightFog = exp(-wy * 0.062f) * (1.0f - exp(-dist * 0.0062f)) * 0.34f;
   float fogAmt = clamp(distFog + heightFog, 0.0f, 0.95f);

   float3 fogCol = u.fogColorAndPadding.xyz;
   fogCol += u.crimsonAndPadding.xyz * 0.075f * exp(-length(wp.xz - float2(-72.0f, -18.0f)) * 0.028f) * (1.0f + spike * 0.35f) * bottleneck;
   fogCol += u.primaryAndPadding.xyz * 0.040f * exp(-length(wp.xz) * 0.028f);
   fogCol += u.secondaryAndPadding.xyz * 0.032f * exp(-length(wp.xz - float2(70.0f, -14.0f)) * 0.032f);
   fogCol *= (1.0f - night * 0.25f);

   col = mix(col, fogCol, fogAmt);
   return float4(sanitizeHdr(col, 2.2f), 1.0f);
}

// ---------------------------------------------------------------------------
// 3. WET RAIN-SLICKED OBSIDIAN PLAZA WITH SUBTLE PCB MICRO-TRACES
// ---------------------------------------------------------------------------
struct FloorOut {
   float4 position [[position]];
   float3 worldPos;
   float4 clipPos;
};

vertex FloorOut floorVertex(
   const device float4 *positions [[buffer(0)]],
   constant MetropolisFrameUniforms &u [[buffer(1)]],
   uint vid [[vertex_id]]
) {
   float3 p = positions[vid].xyz;
   float4 clip = u.viewProjection * float4(p, 1.0f);
   FloorOut out;
   out.worldPos = p;
   out.clipPos = clip;
   out.position = clip;
   return out;
}

fragment float4 floorFragment(
   FloorOut in [[stage_in]],
   constant MetropolisFrameUniforms &u [[buffer(0)]],
   texture2d<float> reflTex [[texture(0)]],
   sampler linearSampler [[sampler(0)]]
) {
   float2 xz = in.worldPos.xz;
   float3 camPos = u.cameraPosAndTime.xyz;
   float time = u.cameraPosAndTime.w;
   float spike = u.flags.y;
   float night = u.flags.z;
   float bottleneck = clamp(u.flags.w, 0.0f, 1.35f);

   float3 V = safeNormalize(camPos - in.worldPos, float3(0.0f, 1.0f, 0.0f));
   float dist = length(camPos - in.worldPos);

   // Multi-scale rain-slicked obsidian puddle & procedural micro-roughness ripples
   float nMacro = fbm3(xz * 0.095f);
   float nMid = valueNoise(xz * 0.65f + float2(14.3f, -9.1f));
   float nFineX = valueNoise(xz * 3.1f + float2(time * 0.14f, -time * 0.08f));
   float nFineZ = valueNoise(xz * 3.1f + float2(5.7f - time * 0.10f, 11.4f + time * 0.09f));
   float puddle = smoothstep(0.30f, 0.76f, nMacro * 0.74f + nMid * 0.26f);

   // Subtle basalt/obsidian architectural plaza paving joints
   float2 tileUv = fract(xz * 0.16f);
   float tileFw = clamp(length(fwidth(xz * 0.16f)), 0.002f, 0.15f);
   float tileSeam = smoothstep(0.025f + tileFw, 0.006f, min(min(tileUv.x, 1.0f - tileUv.x), min(tileUv.y, 1.0f - tileUv.y)));

   // Perturbed wet-surface normal (distance-attenuated so distant reflections never sparkle)
   float fineRippleFade = exp(-dist * 0.014f);
   float rippleAmp = mix(0.040f, 0.008f, puddle) * fineRippleFade;
   float3 floorN = safeNormalize(
      float3((nFineX - 0.5f) * rippleAmp, 1.0f, (nFineZ - 0.5f) * rippleAmp),
      float3(0.0f, 1.0f, 0.0f)
   );
   float NdotV = max(dot(floorN, V), 0.002f);
   float floorRoughness = mix(0.28f, 0.045f, puddle) + tileSeam * 0.14f;

   // Metal NDC -> top-left texture UV for softly blurred half-res planar reflection sampling
   float2 ndc = in.clipPos.xy / max(abs(in.clipPos.w), 1e-5f);
   float2 screenUv = float2(ndc.x * 0.5f + 0.5f, 0.5f - ndc.y * 0.5f);
   float2 uvRipple = (float2(nFineX, nFineZ) - 0.5f) * mix(0.0040f, 0.0012f, puddle) * fineRippleFade;
   float blurOff = mix(0.0085f, 0.0034f, puddle);
   float diagOff = blurOff * 0.7071f;
   float3 planarRefl = reflTex.sample(linearSampler, clamp(screenUv + uvRipple, 0.002f, 0.998f)).rgb * 0.24f
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple + float2(blurOff, 0.0f), 0.002f, 0.998f)).rgb * 0.11f
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple - float2(blurOff, 0.0f), 0.002f, 0.998f)).rgb * 0.11f
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple + float2(0.0f, blurOff), 0.002f, 0.998f)).rgb * 0.11f
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple - float2(0.0f, blurOff), 0.002f, 0.998f)).rgb * 0.11f
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple + float2(diagOff, diagOff), 0.002f, 0.998f)).rgb * 0.08f
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple + float2(-diagOff, diagOff), 0.002f, 0.998f)).rgb * 0.08f
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple + float2(diagOff, -diagOff), 0.002f, 0.998f)).rgb * 0.08f
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple + float2(-diagOff, -diagOff), 0.002f, 0.998f)).rgb * 0.08f;
   planarRefl = sanitizeHdr(planarRefl, 1.25f);

   // Restrained wet-obsidian Fresnel reflection (soft dark stone sheen, never sharp upside-down mirror)
   float3 F_floor = fresnelSchlickRoughness(NdotV, float3(0.036f), floorRoughness);
   float reflWeight = mix(0.16f, 0.38f, puddle) * (1.0f - tileSeam * 0.35f) * exp(-dist * 0.0032f);
   float3 envFallback = sampleNightEnv(reflect(-V, floorN), floorRoughness, u);
   float3 combinedRefl = mix(envFallback * 0.42f, planarRefl, 0.82f);

   float3 basaltBase = u.floorBaseAndPadding.xyz * (1.0f - 0.32f * tileSeam) * mix(1.0f, 0.70f, puddle);
   float3 col = basaltBase + combinedRefl * (F_floor * 0.85f + 0.06f * puddle) * reflWeight;

   // Subtle fine gold/cobalt etched PCB micro-traces embedded under wet obsidian glaze
   float detailFade = exp(-dist * 0.0115f);
   float aaA = length(fwidth(xz * 0.38f));
   float aaB = length(fwidth(xz * 0.78f));
   float traceA = pcbMicroTrace(xz * 0.38f, aaA);
   float traceB = pcbMicroTrace(xz * 0.78f + float2(19.2f, 7.4f), aaB);
   float busPulse = 0.52f + 0.48f * sin(xz.y * 0.22f - time * 2.6f + xz.x * 0.10f);
   float dhNear = exp(-length(xz - float2(-72.0f, -18.0f)) * 0.022f) * bottleneck;
   float grNear = exp(-length(xz - float2(70.0f, -14.0f)) * 0.025f);

   float3 goldMicro = mix(u.amberAndPadding.xyz, float3(0.88f, 0.68f, 0.30f), 0.50f);
   float3 cobaltMicro = mix(u.primaryAndPadding.xyz, float3(0.22f, 0.56f, 0.92f), 0.45f);
   float3 traceCol = mix(cobaltMicro * 0.55f, goldMicro * 0.58f, step(0.54f, hash21(floor(xz * 0.19f))));
   traceCol = mix(traceCol, u.crimsonAndPadding.xyz * 0.88f, clamp(dhNear * 0.85f, 0.0f, 1.0f));
   traceCol = mix(traceCol, u.secondaryAndPadding.xyz * 0.65f, grNear * 0.65f);
   col += traceCol * (traceA * 0.20f + traceB * 0.11f) * busPulse * detailFade * (0.45f + puddle * 0.40f);

   // Hero ground reflection pools on wet obsidian
   col += u.crimsonAndPadding.xyz * exp(-length(xz - float2(-72.0f, -18.0f)) * 0.032f) * (0.24f + spike * 0.12f) * bottleneck * (0.35f + 0.65f * puddle);
   col += u.brightAndPadding.xyz * exp(-length(xz) * 0.042f) * 0.18f * (0.35f + 0.65f * puddle);
   col += u.secondaryAndPadding.xyz * exp(-length(xz - float2(70.0f, -14.0f)) * 0.045f) * 0.12f * (0.35f + 0.65f * puddle);

   float fogAmt = clamp(1.0f - exp(-pow(dist * 0.0042f, 1.55f)), 0.0f, 1.0f);
   float3 fogCol = u.fogColorAndPadding.xyz * 1.25f * (1.0f - night * 0.28f);
   col = mix(col, fogCol, fogAmt);

   return float4(col, 1.0f);
}

// ---------------------------------------------------------------------------
// 4. SWEEPING MULTI-LANE FIBER-OPTIC HIGHWAYS & SMOOTH 3D TUBULAR CONDUITS
// ---------------------------------------------------------------------------
struct HighwayOut {
   float4 position [[position]];
   float3 worldPos;
   float3 tubeNormal;
   float2 uv;
   float4 routeMeta; // routeU, laneType, congested, isConduit
};

vertex HighwayOut highwayVertex(
   const device HighwayRibbonVertexData *vertices [[buffer(0)]],
   constant MetropolisFrameUniforms &u [[buffer(1)]],
   uint vid [[vertex_id]]
) {
   HighwayRibbonVertexData v = vertices[vid];
   float3 p = v.positionAndRouteU.xyz;
   float3 tn = v.conduitFlags.yzw;
   if (u.flags.x < 0.0f) {
      p.y = -p.y;
      tn.y = -tn.y;
   }
   HighwayOut out;
   out.worldPos = p;
   out.tubeNormal = tn;
   out.uv = v.uvAndLaneMeta.xy;
   out.routeMeta = float4(v.positionAndRouteU.w, v.uvAndLaneMeta.z, v.uvAndLaneMeta.w, v.conduitFlags.x);
   out.position = u.viewProjection * float4(p, 1.0f);
   return out;
}

fragment float4 highwayFragment(
   HighwayOut in [[stage_in]],
   constant MetropolisFrameUniforms &u [[buffer(0)]]
) {
   float x = in.uv.x;
   float s = in.uv.y;
   float uRoute = in.routeMeta.x;
   float laneType = in.routeMeta.y;
   float congested = in.routeMeta.z;
   float isConduit = in.routeMeta.w;

   float time = u.cameraPosAndTime.w;
   float mirrorY = u.flags.x;
   float spike = u.flags.y;
   float night = u.flags.z;
   float bottleneck = clamp(u.flags.w, 0.0f, 1.35f);
   float congFactor = congested * smoothstep(0.38f, 0.94f, uRoute) * clamp(bottleneck, 0.0f, 1.0f);
   float dist = length(u.cameraPosAndTime.xyz - in.worldPos);
   float distFade = exp(-dist * 0.0034f);
   float termFade = smoothstep(0.0f, 0.14f, uRoute) * smoothstep(1.0f, 0.86f, uRoute);

   // Whisper-delicate, semi-transparent, unstructured gossamer energy stream (ZERO rigid lanes, ZERO solid rails)
   float d = (x - 0.5f) * 2.0f;
   float softEdge = smoothstep(1.0f, 0.12f, abs(d));
   float veil = exp(-d * d * 3.8f) * softEdge;
   float coreWhisper = exp(-d * d * 14.0f) * 0.36f * softEdge;

   float flowSpeed = (isConduit > 0.5f ? 2.4f : 1.8f) * (1.0f - congFactor * 0.45f);
   float wispA = valueNoise(float2(d * 1.45f + sin(s * 0.035f - time * 0.55f) * 0.35f, s * 0.055f - time * flowSpeed));
   float wispB = valueNoise(float2(d * 2.40f - cos(s * 0.048f + time * 0.42f) * 0.30f, s * 0.110f - time * (flowSpeed * 1.45f) + 7.3f));
   float organicMod = smoothstep(0.18f, 0.88f, wispA * 0.62f + wispB * 0.38f);

   float3 streamCol = mix(u.primaryAndPadding.xyz, float3(0.76f, 0.90f, 1.0f), 0.30f);
   if (laneType > 0.5f && laneType < 1.5f) {
      streamCol = mix(u.secondaryAndPadding.xyz, u.primaryAndPadding.xyz, 0.42f);
   } else if (laneType > 1.5f) {
      streamCol = mix(u.amberAndPadding.xyz * 0.88f, u.crimsonAndPadding.xyz * 1.10f, congFactor);
   }

   float mirrorScale = mirrorY < 0.0f ? 0.36f : 1.0f;
   float profile = veil * (0.30f + 0.60f * organicMod) + coreWhisper * (0.38f + 0.62f * organicMod);
   float alpha = clamp(profile * termFade * distFade * (isConduit > 0.5f ? 0.28f : 0.20f) * mirrorScale, 0.0f, 1.0f);
   if (alpha < 0.003f) {
      discard_fragment();
   }

   float3 col = streamCol * profile * (isConduit > 0.5f ? 0.38f : 0.26f) * termFade * distFade * mirrorScale;
   col *= (1.0f + spike * 0.14f) * (1.0f - night * 0.22f);
   return float4(sanitizeHdr(col, 0.65f), alpha);
}

// ---------------------------------------------------------------------------
// 5. INSTANCED LUMINOUS DATA PACKETS
// ---------------------------------------------------------------------------
struct PacketOut {
   float4 position [[position]];
   float2 localQuad;
   float4 colorAndBoost;
   float dist;
};

vertex PacketOut packetVertex(
   const device float2 *quadVerts [[buffer(0)]],
   const device PacketInstanceData *instances [[buffer(1)]],
   constant MetropolisFrameUniforms &u [[buffer(2)]],
   uint vid [[vertex_id]],
   uint iid [[instance_id]]
) {
   float2 q = quadVerts[vid];
   PacketInstanceData inst = instances[iid];

   float3 p = inst.positionAndLength.xyz;
   float len = inst.positionAndLength.w;
   float3 t = safeNormalize(inst.tangentAndWidth.xyz, float3(0.0f, 0.0f, 1.0f));
   float wid = inst.tangentAndWidth.w;

   if (u.flags.x < 0.0f) {
      p.y = -p.y;
      t.y = -t.y;
   }

   float3 camPos = u.cameraPosAndTime.xyz;
   float3 toCam = safeNormalize(camPos - p, float3(0.0f, 0.0f, 1.0f));
   float3 side = cross(t, toCam);
   float sl = length(side);
   side = sl > 1e-4f ? (side / sl) : float3(1.0f, 0.0f, 0.0f);

   float3 wp = p + t * (q.y * len * 0.5f) + side * (q.x * wid);
   PacketOut out;
   out.localQuad = q;
   out.colorAndBoost = inst.colorAndBoost;
   out.dist = length(camPos - wp);
   out.position = u.viewProjection * float4(wp, 1.0f);
   return out;
}

fragment float4 packetFragment(PacketOut in [[stage_in]]) {
   // Delicate translucent drifting optical data mote (soft feathered tail, never blinding)
   float u = in.localQuad.y * 0.5f + 0.5f;
   float tail = pow(max(smoothstep(0.0f, 0.88f, u), 1e-5f), 2.1f) * smoothstep(1.0f, 0.86f, u);
   float head = exp(-pow((u - 0.86f) * 8.5f, 2.0f));
   float acrossCore = exp(-pow(in.localQuad.x * 3.4f, 2.0f));
   float acrossHalo = exp(-pow(in.localQuad.x * 1.8f, 2.0f));
   float edgeMask = smoothstep(1.0f, 0.45f, abs(in.localQuad.x)) * smoothstep(1.0f, 0.72f, abs(in.localQuad.y));
   float core = (tail * 0.48f * acrossCore + head * 0.76f * acrossHalo) * edgeMask;

   float distFade = exp(-in.dist * 0.0028f);
   float3 col = mix(in.colorAndBoost.rgb, float3(0.92f, 0.96f, 1.0f), clamp(head * acrossCore * 0.42f, 0.0f, 1.0f))
      * in.colorAndBoost.a * core * distFade * 0.56f;
   col = sanitizeHdr(col, 1.05f);
   float alpha = clamp(core * distFade * 0.46f, 0.0f, 1.0f);
   if (alpha < 0.004f) {
      discard_fragment();
   }
   return float4(col, alpha);
}

// ---------------------------------------------------------------------------
// 6. HOLOGRAPHIC FX (Shockwave Vortex, Orbital Halos, God-Rays, Mist, Beacon)
// ---------------------------------------------------------------------------
struct RingOut {
   float4 position [[position]];
   float2 uv;
   float3 worldPos;
};

vertex RingOut ringVertex(
   const device FXQuadVertexData *quadVerts [[buffer(0)]],
   constant MetropolisFrameUniforms &frame [[buffer(1)]],
   constant MetropolisFXUniforms &fx [[buffer(2)]],
   uint vid [[vertex_id]]
) {
   FXQuadVertexData v = quadVerts[vid];
   float4 wp = fx.modelMatrix * float4(v.posAndUv.xy, 0.0f, 1.0f);
   if (frame.flags.x < 0.0f) {
      wp.y = -wp.y;
   }
   RingOut out;
   out.uv = v.posAndUv.zw;
   out.worldPos = wp.xyz;
   out.position = frame.viewProjection * wp;
   return out;
}

fragment float4 ringFragment(
   RingOut in [[stage_in]],
   constant MetropolisFrameUniforms &frame [[buffer(0)]],
   constant MetropolisFXUniforms &fx [[buffer(1)]]
) {
   float2 p = in.uv * 2.0f - 1.0f;
   float r = length(p);
   float ang = atan2(p.y, p.x);

   float time = frame.cameraPosAndTime.w;
   float spike = frame.flags.y;
   float fxParam = fx.colorAAndParam.w;
   int fxType = int(fx.colorBAndType.w + 0.5f);
   float3 colorA = fx.colorAAndParam.xyz;
   float3 colorB = fx.colorBAndType.xyz;

   if (fxType == 0) {
      // Swirling molten crimson bottleneck shockwave vortex rings
      if (r > 1.0f || r < 0.16f) {
         discard_fragment();
      }
      float spin = time * (0.95f + spike * 0.55f) + fxParam * 2.1f;
      float sw = fbm4(float2(ang * 2.5f - spin + r * 4.5f, r * 6.0f - time * 1.1f));
      float sw2 = fbm4(float2(ang * 5.0f + spin * 1.4f - r * 3.0f, r * 9.0f + time * 0.8f));

      float ring1 = exp(-pow((r - 0.34f) * 18.0f, 2.0f));
      float ring2 = exp(-pow((r - 0.62f) * 14.0f, 2.0f));
      float ring3 = exp(-pow((r - 0.86f) * 13.0f, 2.0f));
      float waveR = fract(time * (0.28f + spike * 0.14f) + fxParam * 0.33f);
      float pulseRing = exp(-pow((r - (0.24f + waveR * 0.72f)) * 22.0f, 2.0f)) * (1.0f - waveR);

      float arcs = smoothstep(0.28f, 0.82f, sw * 0.68f + sw2 * 0.42f);
      float body = (ring1 * 1.35f + ring2 * 1.15f + ring3 * 0.85f + pulseRing * 1.45f) * (0.52f + 0.85f * arcs);
      float halo = smoothstep(1.0f, 0.28f, r) * smoothstep(0.16f, 0.35f, r) * sw * 0.42f;

      float rawLoad = clamp(frame.flags.w, 0.0f, 1.0f);
      float smoothFade = rawLoad * rawLoad * (3.0f - 2.0f * rawLoad);
      float intensity = (body + halo) * (0.72f + spike * 0.30f) * smoothFade;
      float3 col = sanitizeHdr(mix(colorA, colorB, clamp(ring1 * 0.40f + pulseRing * 0.55f + sw2 * 0.22f, 0.0f, 1.0f)) * intensity * 0.95f, 1.55f);
      float alpha = clamp(intensity * 0.62f, 0.0f, 1.0f);
      if (alpha < 0.004f) {
         discard_fragment();
      }
      return float4(col, alpha);
   } else if (fxType == 1) {
      // Workstation spinning cyan holographic orbital halos
      if (r > 1.0f || r < 0.42f) {
         discard_fragment();
      }
      float a = ang + time * (0.45f + fxParam * 0.25f);
      float rMain = exp(-pow((r - 0.82f) * 42.0f, 2.0f));
      float rSub = exp(-pow((r - 0.68f) * 55.0f, 2.0f)) * 0.65f;
      float ticks = step(0.45f, fract(a * 12.0f / 6.2831853f)) * exp(-pow((r - 0.75f) * 28.0f, 2.0f)) * 0.55f;
      float segMask = smoothstep(-0.3f, 0.6f, sin(a * 3.0f + fxParam * 2.0f)) * 0.65f + 0.35f;
      float val = (rMain + rSub + ticks) * segMask;
      if (val < 0.015f) {
         discard_fragment();
      }
      float3 col = mix(colorA, colorB, rMain) * val * 1.95f;
      return float4(col, clamp(val, 0.0f, 1.0f));
   } else if (fxType == 2) {
      // Soft diagonal volumetric god-ray light shafts behind Workstation
      float horizFade = pow(max(0.0f, 1.0f - abs(p.x)), 2.2f);
      float vertFade = smoothstep(0.0f, 0.28f, in.uv.y) * pow(max(0.0f, 1.0f - in.uv.y), 1.35f);
      float rayTex = 0.68f + 0.32f * valueNoise(float2(in.uv.x * 5.0f + fxParam * 3.1f, in.uv.y * 2.5f - time * 0.06f));
      float val = horizFade * vertFade * rayTex * fxParam;
      if (val < 0.003f) {
         discard_fragment();
      }
      return float4(colorA * val * 0.42f, val * 0.42f);
   } else if (fxType == 3) {
      // Camera-safe drifting low-altitude ground mist plumes (smooth camera attenuation + subtle <= 0.14 max opacity)
      if (r > 1.0f) {
         discard_fragment();
      }
      float camDist = length(in.worldPos - frame.cameraPosAndTime.xyz);
      float camFade = smoothstep(38.0f, 90.0f, camDist);
      if (camFade < 0.004f) {
         discard_fragment();
      }
      float radFade = pow(max(0.0f, 1.0f - r), 2.3f);
      float wisp = fbm4(in.uv * 3.2f + float2(time * 0.025f + fxParam * 4.7f, -time * 0.015f));
      float density = min(0.14f, radFade * smoothstep(0.20f, 0.86f, wisp) * 0.14f * camFade);
      if (density < 0.003f) {
         discard_fragment();
      }
      return float4(colorA * density, density);
   } else {
      // Outer-rim offline lattice pulsing red aviation beacon (strictly clamped to avoid white bloom orb)
      if (r > 1.0f) {
         discard_fragment();
      }
      float pulse = 0.65f + 0.35f * sin(time * 2.6f);
      float core = exp(-r * r * 72.0f) * 1.15f;
      float halo = exp(-r * 6.5f) * 0.42f;
      float streak = exp(-abs(p.y) * 32.0f) * exp(-abs(p.x) * 4.2f) * 0.28f;
      float val = (core + halo + streak) * pulse;
      float3 col = sanitizeHdr(mix(colorA, float3(1.0f, 0.62f, 0.54f), clamp(core * 0.35f, 0.0f, 1.0f)) * val, 1.45f);
      return float4(col, clamp(val * 0.85f, 0.0f, 1.0f));
   }
}

// ---------------------------------------------------------------------------
// 7. DUAL-STAGE SEPARABLE GAUSSIAN HDR BLOOM & ACES FILMIC COMPOSITE
// ---------------------------------------------------------------------------
fragment float4 bloomExtractFragment(
   FullscreenOut in [[stage_in]],
   texture2d<float> sceneTex [[texture(0)]],
   sampler linearSampler [[sampler(0)]]
) {
   float3 c = sanitizeHdr(sceneTex.sample(linearSampler, in.uv).rgb, 2.2f);
   float lum = dot(c, float3(0.2126f, 0.7152f, 0.0722f));
   const float knee = 0.22f;
   const float thresh = 0.88f;
   float rq = clamp(lum - thresh + knee, 0.0f, 2.0f * knee);
   rq = (rq * rq) / (4.0f * knee + 1e-4f);
   float w = max(rq, lum - thresh) / max(lum, 1e-4f);
   return float4(min(c * max(w, 0.0f), float3(1.4f)), 1.0f);
}

fragment float4 bloomBlurFragment(
   FullscreenOut in [[stage_in]],
   constant MetropolisBlurUniforms &u [[buffer(0)]],
   texture2d<float> sourceTex [[texture(0)]],
   sampler linearSampler [[sampler(0)]]
) {
   constexpr float weights[5] = {0.227027f, 0.1945946f, 0.1216216f, 0.054054f, 0.016216f};
   float3 sum = sourceTex.sample(linearSampler, in.uv).rgb * weights[0];
   for (int i = 1; i < 5; i++) {
      float2 offset = u.texelDirection * float(i);
      sum += sourceTex.sample(linearSampler, in.uv + offset).rgb * weights[i];
      sum += sourceTex.sample(linearSampler, in.uv - offset).rgb * weights[i];
   }
   return float4(sum, 1.0f);
}

fragment float4 compositeFragment(
   FullscreenOut in [[stage_in]],
   constant MetropolisCompositeUniforms &u [[buffer(0)]],
   texture2d<float> sceneTex [[texture(0)]],
   texture2d<float> bloomTightTex [[texture(1)]],
   texture2d<float> bloomWideTex [[texture(2)]],
   sampler linearSampler [[sampler(0)]]
) {
   float2 virtualUv = u.virtualUvRect.xy + in.uv * u.virtualUvRect.zw;
   float2 centered = virtualUv - 0.5f;
   float r2 = dot(centered, centered);
   float2 caOff = centered * (0.0018f * r2);

   float3 hdr;
   hdr.r = sceneTex.sample(linearSampler, in.uv + caOff).r;
   hdr.g = sceneTex.sample(linearSampler, in.uv).g;
   hdr.b = sceneTex.sample(linearSampler, in.uv - caOff).b;

   float3 bloom = bloomTightTex.sample(linearSampler, in.uv).rgb * 0.16f
      + bloomWideTex.sample(linearSampler, in.uv).rgb * 0.18f;

   bool hdrActive = u.edrHeadroom > 1.05f;
   float hdrClamp = hdrActive ? 6.0f : 3.0f;
   float bloomClamp = hdrActive ? 2.4f : 1.2f;
   float3 col = (sanitizeHdr(hdr, hdrClamp) + sanitizeHdr(bloom, bloomClamp)) * u.luminanceScale;
   col *= (1.10f - u.nightFactor * 0.14f);

   float vig = 1.0f - smoothstep(0.28f, 1.05f, length(centered * float2(1.18f, 1.05f)));

   if (u.isExtendedLinear > 0.5f) {
      float peak = hdrActive ? min(u.edrHeadroom, 4.5f) : 1.0f;
      float3 baseLinear = acesFilmic(col);
      if (hdrActive) {
         float lum = dot(col, float3(0.2126f, 0.7152f, 0.0722f));
         float excess = max(0.0f, lum - 0.85f);
         float boost = (excess / (1.0f + excess * 0.45f)) * max(0.0f, peak - 1.0f);
         float3 chroma = col / max(lum, 1e-4f);
         baseLinear = min(baseLinear + chroma * boost, float3(peak));
      }
      baseLinear *= mix(0.62f, 1.0f, vig);
      return float4(max(baseLinear, float3(0.0f)), 1.0f);
   }

   col = acesFilmic(col);
   col = pow(max(col, float3(1e-5f)), float3(1.0f / 2.2f));
   col *= mix(0.62f, 1.0f, vig);
   return float4(clamp(col, 0.0f, 1.0f), 1.0f);
}

// ---------------------------------------------------------------------------
// 8. CORETEXT HUD OVERLAY COMPOSITE (WITH OLED DRIFT & LINEAR EDR CALIBRATION)
// ---------------------------------------------------------------------------
vertex FullscreenOut overlayVertex(uint vid [[vertex_id]]) {
   FullscreenOut out;
   float2 uv = float2(float((vid & 1u) * 2u), float((vid >> 1u) * 2u));
   out.uv = uv;
   out.position = float4(uv.x * 2.0f - 1.0f, 1.0f - uv.y * 2.0f, 0.0f, 1.0f);
   return out;
}

fragment float4 overlayFragment(
   FullscreenOut in [[stage_in]],
   constant MetropolisOverlayUniforms &u [[buffer(0)]],
   texture2d<float> hudTex [[texture(0)]],
   sampler linearSampler [[sampler(0)]]
) {
   float2 shiftedUv = in.uv - u.uvShift;
   if (shiftedUv.x < 0.0f || shiftedUv.x > 1.0f || shiftedUv.y < 0.0f || shiftedUv.y > 1.0f) {
      return float4(0.0f);
   }
   float4 sample = hudTex.sample(linearSampler, shiftedUv);
   if (u.edrUiScale > 0.0f && sample.a > 1e-4f) {
      float3 unpremul = clamp(sample.rgb / sample.a, 0.0f, 1.0f);
      float3 linearRgb = pow(max(unpremul, float3(1e-5f)), float3(2.2f)) * u.edrUiScale;
      float alpha = sample.a * u.opacity;
      return float4(linearRgb * alpha, alpha);
   }
   return sample * u.opacity;
}

using SharpGen.Runtime;
using Vortice.D3DCompiler;
using Vortice.Direct3D;

namespace Vigilia.Windows;

internal static class MetropolisShaders
{
   public const string FullscreenVertexSource = """
      struct VSOut
      {
         float4 Pos : SV_POSITION;
         float2 Uv  : TEXCOORD0;
      };

      VSOut MainVS(uint vid : SV_VertexID)
      {
         VSOut o;
         float2 uv = float2((vid << 1) & 2, vid & 2);
         o.Uv = uv;
         o.Pos = float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.9999, 1.0);
         return o;
      }
      """;

   public const string SkyPixelSource = """
      cbuffer SkyConstants : register(b0)
      {
         row_major float4x4 uInvVP;
         float4 uCamPosTime;      // xyz = camPos, w = time
         float4 uParams;          // x = mirrorY, y = night, z = spike, w = unused
         float4 uSkyZenith;
         float4 uSkyHorizon;
         float4 uPrimary;
         float4 uCrimson;
         float4 uSecondary;
      };

      struct PSIn
      {
         float4 Pos : SV_POSITION;
         float2 Uv  : TEXCOORD0;
      };

      float Hash21(float2 p)
      {
         p = frac(p * float2(123.34, 456.21));
         p += dot(p, p + 45.32);
         return frac(p.x * p.y);
      }

      float Noise2D(float2 p)
      {
         float2 i = floor(p);
         float2 f = frac(p);
         f = f * f * (3.0 - 2.0 * f);
         return lerp(
            lerp(Hash21(i), Hash21(i + float2(1.0, 0.0)), f.x),
            lerp(Hash21(i + float2(0.0, 1.0)), Hash21(i + float2(1.0, 1.0)), f.x),
            f.y);
      }

      float Fbm(float2 p)
      {
         float v = 0.0;
         float a = 0.5;
         float2x2 m = float2x2(0.80, 0.60, -0.60, 0.80);
         [unroll]
         for(int i = 0; i < 5; i++)
         {
            v += a * Noise2D(p);
            p = mul(p, m) * 2.04;
            a *= 0.5;
         }
         return v;
      }

      float4 MainPS(PSIn input) : SV_TARGET
      {
         float2 ndcXY = float2(input.Uv.x * 2.0 - 1.0, 1.0 - input.Uv.y * 2.0);
         float4 ndcNear = mul(float4(ndcXY, 0.0, 1.0), uInvVP);
         float4 ndcFar  = mul(float4(ndcXY, 1.0, 1.0), uInvVP);
         float3 wNear = ndcNear.xyz / max(abs(ndcNear.w), 1e-5) * sign(ndcNear.w);
         float3 wFar  = ndcFar.xyz / max(abs(ndcFar.w), 1e-5) * sign(ndcFar.w);
         float3 rd = normalize(wFar - wNear);
         if(uParams.x < 0.0)
         {
            rd.y = abs(rd.y);
         }

         float time = uCamPosTime.w;
         float night = uParams.y;
         float elev = saturate(rd.y);
         float horiz = pow(max(1.0 - elev, 1e-5), 3.2);
         float3 col = lerp(uSkyZenith.rgb, uSkyHorizon.rgb, horiz);

         float2 cloudUv = rd.xz / (rd.y + 0.22) * 1.45 + float2(time * 0.006, -time * 0.003);
         float c1 = Fbm(cloudUv * 1.15);
         float c2 = Fbm(cloudUv * 2.35 - float2(time * 0.010, 0.0));
         float cloudMask = smoothstep(0.32, 0.82, c1 * 0.72 + c2 * 0.35) * smoothstep(0.0, 0.22, elev) * (1.0 - elev * 0.65);

         float az = atan2(rd.x, -rd.z);
         float centerGlow = exp(-pow(az * 2.4, 2.0)) * exp(-elev * 5.0);
         float westGlow   = exp(-pow((az + 0.52) * 3.8, 2.0)) * exp(-elev * 6.5);
         float eastGlow   = exp(-pow((az - 0.50) * 3.8, 2.0)) * exp(-elev * 6.8);

         float3 cloudTint = uSkyHorizon.rgb * 1.32
            + uPrimary.rgb * (0.042 * centerGlow)
            + uCrimson.rgb * (0.048 * westGlow)
            + uSecondary.rgb * (0.028 * eastGlow);

         col += cloudTint * cloudMask * 0.70;
         float mistBand = exp(-elev * 11.0);
         col += (uSkyHorizon.rgb * 0.38 + uPrimary.rgb * 0.020 * centerGlow + uCrimson.rgb * 0.026 * westGlow) * mistBand;
         col *= (1.0 - night * 0.28);

         return float4(col, 1.0);
      }
      """;

   public const string BuildingVertexSource = """
      cbuffer BuildingConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosTime;      // xyz = camPos, w = time
         float4 uParams;          // x = mirrorY, y = spike, z = night, w = unused
         float4 uSkyZenith;
         float4 uSkyHorizon;
         float4 uFogColor;
         float4 uMetalBase;
         float4 uPrimary;
         float4 uBright;
         float4 uSecondary;
         float4 uAmber;
         float4 uCrimson;
         float4 uHeroLoads0;      // x=slot0, y=slot1, z=slot2, w=slot3
         float4 uHeroLoads1;      // x=slot4, y=bottleneck0, z=bottleneck1, w=bottleneck2
         float4 uHeroBottleneckB; // x=bottleneck3, y=bottleneck4, z=unused, w=unused
      };

      struct VSIn
      {
         float3 Pos  : POSITION;
         float3 Norm : NORMAL;
         float2 Uv   : TEXCOORD0;
         float4 Meta : TEXCOORD1;
      };

      struct VSOut
      {
         float4 Pos      : SV_POSITION;
         float3 WorldPos : TEXCOORD0;
         float3 Norm     : TEXCOORD1;
         float2 Uv       : TEXCOORD2;
         nointerpolation float4 Meta : TEXCOORD3;
      };

      VSOut MainVS(VSIn input)
      {
         float3 p = input.Pos;
         float3 n = input.Norm;
         if(uParams.x < 0.0)
         {
            p.y = -p.y;
            n.y = -n.y;
         }

         VSOut o;
         o.WorldPos = p;
         o.Norm = normalize(n);
         o.Uv = input.Uv;
         o.Meta = input.Meta;
         o.Pos = mul(float4(p, 1.0), uVP);
         return o;
      }
      """;

   public const string BuildingPixelSource = """
      cbuffer BuildingConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosTime;      // xyz = camPos, w = time
         float4 uParams;          // x = mirrorY, y = spike, z = night, w = unused
         float4 uSkyZenith;
         float4 uSkyHorizon;
         float4 uFogColor;
         float4 uMetalBase;
         float4 uPrimary;
         float4 uBright;
         float4 uSecondary;
         float4 uAmber;
         float4 uCrimson;
         float4 uHeroLoads0;      // x=slot0, y=slot1, z=slot2, w=slot3
         float4 uHeroLoads1;      // x=slot4, y=bottleneck0, z=bottleneck1, w=bottleneck2
         float4 uHeroBottleneckB; // x=bottleneck3, y=bottleneck4, z=unused, w=unused
      };

      struct PSIn
      {
         float4 Pos      : SV_POSITION;
         float3 WorldPos : TEXCOORD0;
         float3 Norm     : TEXCOORD1;
         float2 Uv       : TEXCOORD2;
         nointerpolation float4 Meta : TEXCOORD3;
      };

      static const float PI = 3.14159265;

      uint HashUint(uint x)
      {
         x = (x ^ 61u) ^ (x >> 16u);
         x *= 9u;
         x = x ^ (x >> 4u);
         x *= 0x27d4eb2du;
         x = x ^ (x >> 15u);
         return x;
      }

      float HashInt(int a, int b, uint c, uint salt)
      {
         uint h = HashUint((uint)(a + 65536) * 374761393u
            ^ HashUint((uint)(b + 65536) * 668265263u)
            ^ HashUint(c * 2246822519u + salt * 3266489917u));
         return (float)(h & 0x00FFFFFFu) * (1.0 / 16777216.0);
      }

      float3 SafeNormalize(float3 v, float3 fallback)
      {
         float lenSq = dot(v, v);
         return lenSq > 1e-10 ? v * rsqrt(lenSq) : fallback;
      }

      float3 SanitizeHdr(float3 c, float maxVal)
      {
         if(any(isnan(c)) || any(isinf(c)))
         {
            return float3(0.0, 0.0, 0.0);
         }
         return min(max(c, float3(0.0, 0.0, 0.0)), float3(maxVal, maxVal, maxVal));
      }

      float Hash12(float2 p)
      {
         float3 p3 = frac(float3(p.xyx) * 0.1031);
         p3 += dot(p3, p3.yzx + 33.33);
         return frac((p3.x + p3.y) * p3.z);
      }

      float Hash13(float3 p3)
      {
         p3 = frac(p3 * 0.1031);
         p3 += dot(p3, p3.zyx + 31.32);
         return frac((p3.x + p3.y) * p3.z);
      }

      float Noise2D(float2 p)
      {
         float2 i = floor(p);
         float2 f = frac(p);
         f = f * f * (3.0 - 2.0 * f);
         return lerp(
            lerp(Hash12(i), Hash12(i + float2(1.0, 0.0)), f.x),
            lerp(Hash12(i + float2(0.0, 1.0)), Hash12(i + float2(1.0, 1.0)), f.x),
            f.y);
      }

      float GetHeroLoad(float role)
      {
         if(role < 1.5) return uHeroLoads0.x;
         if(role < 2.5) return uHeroLoads0.y;
         if(role < 3.5) return uHeroLoads0.z;
         if(role < 4.5) return uHeroLoads0.w;
         return uHeroLoads1.x;
      }

      float GetHeroBottleneck(float role)
      {
         if(role < 1.5) return uHeroLoads1.y;
         if(role < 2.5) return uHeroLoads1.z;
         if(role < 3.5) return uHeroLoads1.w;
         if(role < 4.5) return uHeroBottleneckB.x;
         return uHeroBottleneckB.y;
      }

      float DistributionGGX(float NdotH, float roughness)
      {
         float a = roughness * roughness;
         float a2 = a * a;
         float denom = (NdotH * NdotH) * (a2 - 1.0) + 1.0;
         return a2 / max(PI * denom * denom, 1e-5);
      }

      float GeometrySchlickGGX(float NdotV, float roughness)
      {
         float r = roughness + 1.0;
         float k = (r * r) / 8.0;
         return NdotV / max(NdotV * (1.0 - k) + k, 1e-5);
      }

      float GeometrySmith(float NdotV, float NdotL, float roughness)
      {
         return GeometrySchlickGGX(NdotV, roughness) * GeometrySchlickGGX(NdotL, roughness);
      }

      float3 FresnelSchlick(float cosTheta, float3 F0)
      {
         float t = saturate(1.0 - cosTheta);
         float t2 = t * t;
         return F0 + (1.0 - F0) * (t2 * t2 * t);
      }

      float3 FresnelSchlickRoughness(float cosTheta, float3 F0, float roughness)
      {
         float t = saturate(1.0 - cosTheta);
         float t2 = t * t;
         float3 maxF = max(float3(1.0 - roughness, 1.0 - roughness, 1.0 - roughness), F0);
         return F0 + (maxF - F0) * (t2 * t2 * t);
      }

      float3 EvalPbrDirect(float3 N, float3 V, float3 L, float3 radiance, float3 albedo, float metallic, float roughness, float3 F0)
      {
         float NdotL = max(dot(N, L), 0.0);
         if(NdotL <= 1e-4)
         {
            return float3(0.0, 0.0, 0.0);
         }

         float3 H = SafeNormalize(V + L, N);
         float NdotV = max(dot(N, V), 0.002);
         float NdotH = max(dot(N, H), 0.0);
         float HdotV = max(dot(H, V), 0.0);

         // Enforce physically bounded direct-light roughness floor so smooth glass never creates 10,000-luminance GGX fireflies
         float effRough = max(roughness, 0.16);
         float D = DistributionGGX(NdotH, effRough);
         float G = GeometrySmith(NdotV, NdotL, effRough);
         float3 F = FresnelSchlick(HdotV, F0);

         float3 spec = min((D * G * F) / max(4.0 * NdotV * NdotL, 1e-4), float3(1.6, 1.6, 1.6));
         float3 kD = (1.0 - F) * (1.0 - metallic);
         return (kD * albedo / PI + spec) * radiance * NdotL;
      }

      float3 SampleNightEnv(float3 R, float roughness, float time)
      {
         float elev = R.y;
         float upMask = saturate(elev);
         float horiz = pow(max(1.0 - abs(elev), 1e-5), 4.5);

         // Moody nocturnal overcast sky gradient
         float3 skyCol = lerp(uSkyZenith.rgb * 1.12, uSkyHorizon.rgb * 1.80, pow(max(1.0 - upMask, 1e-5), 2.8));

         // Smooth low-frequency night cloud deck
         float2 cloudUv = R.xz / (max(elev, 0.08) + 0.30) * 1.15 + float2(time * 0.004, -time * 0.002);
         float c1 = Noise2D(cloudUv * 1.05);
         float c2 = Noise2D(cloudUv * 2.10 + float2(7.3, -4.1));
         float cloudVal = smoothstep(0.34, 0.84, c1 * 0.68 + c2 * 0.34) * smoothstep(0.0, 0.22, elev) * (1.0 - upMask * 0.68);
         float3 cloudLit = uSkyHorizon.rgb * 1.60 + float3(0.042, 0.058, 0.088) + uPrimary.rgb * 0.022;
         skyCol += cloudLit * cloudVal * (1.0 - roughness * 0.65);

         // Distant horizon glow
         float az = atan2(R.x, -R.z);
         float westGlow = exp(-pow((az + 0.55) * 2.6, 2.0));
         float eastGlow = exp(-pow((az - 0.52) * 2.6, 2.0));
         float3 urbanBand = (float3(0.075, 0.088, 0.115) + uSkyHorizon.rgb * 1.05
            + uCrimson.rgb * (0.065 * westGlow)
            + uPrimary.rgb * 0.040
            + uSecondary.rgb * (0.032 * eastGlow)) * exp(-abs(elev - 0.025) * 8.5);
         skyCol += urbanBand;

         // Smooth moonlit sky specular lobe
         float3 moonDir = normalize(float3(0.32, 0.72, 0.62));
         float moonSpec = pow(max(dot(R, moonDir), 1e-5), lerp(28.0, 3.5, roughness));
         skyCol += float3(0.20, 0.28, 0.42) * moonSpec * (1.0 - roughness * 0.65);

         // Lower hemisphere: dark wet obsidian reflection
         float groundMask = smoothstep(0.02, -0.16, elev);
         float3 groundRefl = uSkyZenith.rgb * 0.42 + float3(0.045, 0.055, 0.075) * exp(elev * 3.5);

         float3 sharpEnv = lerp(skyCol, groundRefl, groundMask);
         float3 smoothEnv = lerp(uSkyZenith.rgb * 0.65 + float3(0.010, 0.014, 0.022), uSkyHorizon.rgb * 1.25 + float3(0.024, 0.028, 0.038), horiz * 0.65 + upMask * 0.35);
         return lerp(sharpEnv, smoothEnv, saturate(roughness * 1.15));
      }

      float3 EvaluateInteriorRoom(
         float2 uvRoom,
         float2 uvPane,
         int2 roomCell,
         uint bldIdU,
         float role,
         float wy,
         float towerH,
         float heroLoad,
         float heroHot,
         float3 I,
         float3 T,
         float3 B,
         float3 Ngeo,
         float detailFade,
         float time,
         float spike)
      {
         float roomSeed = HashInt(roomCell.x, roomCell.y, bldIdU, 1u);
         float floorSeed = HashInt(0, roomCell.y, bldIdU, 2u);
         float suiteSeed = HashInt(roomCell.x / 3, roomCell.y, bldIdU, 3u);

         bool isLobby = wy < 3.4;
         bool isStandbyHero = (role > 0.5) && (heroLoad <= 0.005) && (heroHot < 0.5);

         float occThreshold = 0.64;
         if(isLobby)
         {
            occThreshold = 0.20;
         }
         else if(isStandbyHero)
         {
            occThreshold = 0.85;
         }
         else if(role > 0.5)
         {
            occThreshold = saturate(0.58 - heroLoad * 0.16 - heroHot * 0.14);
         }
         else
         {
            float floorActive = step(0.34, floorSeed);
            float suiteCluster = step(0.36, suiteSeed);
            occThreshold = (floorActive * suiteCluster > 0.5) ? 0.46 : 0.87;
         }

         float isLit = step(occThreshold, roomSeed);

         // Raycast into 3D architectural room cavity [-1,1] x [-1,1] x [-roomDepth, 0] with sign-preserving safe divisors
         float roomDepth = 1.45 + HashInt(roomCell.x, roomCell.y, bldIdU, 4u) * 0.65;
         float2 clampedRoomUv = clamp(uvRoom, 0.002, 0.998);
         float3 ro = float3(clampedRoomUv.x * 2.0 - 1.0, clampedRoomUv.y * 2.0 - 1.0, 0.0);
         float3 rd = float3(dot(I, T), dot(I, B), dot(I, Ngeo));
         rd.x *= 0.72;
         rd.z = min(rd.z, -0.08);

         float tBack = -roomDepth / rd.z;
         float safeRdX = rd.x >= 0.0 ? max(rd.x, 1e-4) : min(rd.x, -1e-4);
         float safeRdY = rd.y >= 0.0 ? max(rd.y, 1e-4) : min(rd.y, -1e-4);
         float tWallX = ((rd.x >= 0.0 ? 1.0 : -1.0) - ro.x) / safeRdX;
         float tWallY = ((rd.y >= 0.0 ? 1.0 : -1.0) - ro.y) / safeRdY;

         float tHit = max(0.0, min(tBack, min(tWallX, tWallY)));
         float3 hitP = clamp(ro + rd * tHit, float3(-1.0, -1.0, -roomDepth), float3(1.0, 1.0, 0.0));
         float depthFrac = saturate(-hitP.z / roomDepth);

         // Cohesive cinematic night-office architectural color temperatures (alabaster/tungsten + cool overcast slate-blue)
         float tempRnd = HashInt(roomCell.x, roomCell.y, bldIdU, 5u);
         float3 warmAlabaster = float3(1.00, 0.88, 0.71);   // #FFE0B5
         float3 warmTungsten  = float3(0.98, 0.76, 0.52);
         float3 coolSlateBlue = float3(0.72, 0.83, 0.94);   // #B8D4F0
         float3 heroCoreBlue  = float3(0.64, 0.80, 0.96);

         float3 roomLightCol = warmAlabaster;
         if(tempRnd > 0.36 && tempRnd <= 0.62)
         {
            roomLightCol = warmTungsten;
         }
         else if(tempRnd > 0.62)
         {
            roomLightCol = coolSlateBlue;
         }

         if(isLobby)
         {
            roomLightCol = lerp(warmTungsten, warmAlabaster, 0.55);
         }
         else if(role > 0.5 && !isStandbyHero)
         {
            if(role < 1.5)
            {
               roomLightCol = lerp(coolSlateBlue, heroCoreBlue, 0.50);
               roomLightCol = lerp(roomLightCol, lerp(uCrimson.rgb, warmTungsten, 0.45), heroHot * 0.45);
            }
            else if(role < 2.5 || heroHot > 0.5)
            {
               float hNorm = saturate(wy / max(towerH, 1.0));
               float heatBand = exp(-pow((hNorm - 0.52) * 2.5, 2.0));
               float3 warmCompute = lerp(warmAlabaster, float3(1.00, 0.62, 0.36), saturate(0.45 + heatBand * 0.35 + heroHot * 0.25));
               roomLightCol = lerp(warmCompute, uCrimson.rgb * 0.95 + float3(0.25, 0.12, 0.08), heroHot * 0.32);
            }
            else if(role < 3.5)
            {
               roomLightCol = lerp(coolSlateBlue, float3(0.76, 0.90, 0.88), 0.42);
            }
            else
            {
               roomLightCol = lerp(warmAlabaster, warmTungsten, 0.45);
            }
         }
         else if(isStandbyHero)
         {
            roomLightCol = coolSlateBlue * 0.48;
         }

         // Smooth, physically plausible interior room shading (ZERO high-frequency stipple or pixel noise!)
         float3 surfaceCol = float3(0.0, 0.0, 0.0);
         float hx2 = hitP.x * hitP.x;
         float hy2 = hitP.y * hitP.y;
         float cornerAO = (1.0 - hx2 * hx2 * 0.28) * (1.0 - hy2 * hy2 * 0.22);
         float depthAtten = 1.0 / (1.0 + depthFrac * 1.15);

         if(tWallY <= tBack && tWallY <= tWallX)
         {
            if(hitP.y > 0.0)
            {
               // Smooth soft architectural ceiling cove / recessed indirect light wash
               float centerPanel = smoothstep(0.86, 0.32, abs(hitP.x)) * smoothstep(0.95, 0.15, depthFrac);
               float3 ceilBase = float3(0.14, 0.15, 0.18) * depthAtten;
               surfaceCol = ceilBase + roomLightCol * (0.62 + centerPanel * 1.35 * detailFade) * depthAtten;
            }
            else
            {
               // Subtle dark carpeted office floor with soft overhead light pool
               float pool = exp(-hitP.x * hitP.x * 1.5) * (1.0 - depthFrac * 0.55);
               surfaceCol = roomLightCol * (0.14 + pool * 0.24) * cornerAO;
            }
         }
         else if(tBack <= tWallX)
         {
            // Smooth back wall downwash gradient
            float downwash = lerp(0.30, 0.98, smoothstep(-0.95, 0.88, hitP.y));
            float subtleColumn = 1.0 - 0.14 * smoothstep(0.86, 0.96, abs(hitP.x));
            surfaceCol = roomLightCol * float3(0.52, 0.50, 0.48) * downwash * subtleColumn * depthAtten * cornerAO;
         }
         else
         {
            // Smooth side wall perspective gradient
            float downwash = lerp(0.28, 0.92, smoothstep(-0.95, 0.88, hitP.y));
            surfaceCol = roomLightCol * float3(0.42, 0.41, 0.43) * downwash * depthAtten * cornerAO;
         }

         // Smooth low-frequency interior architectural partition / desk / datacenter column silhouette (faded smoothly with distance)
         if(detailFade > 0.02)
         {
            float tMid = (-roomDepth * 0.48) / rd.z;
            if(tMid > 0.0 && tMid < tHit)
            {
               float3 midP = ro + rd * tMid;
               if(abs(midP.x) < 1.0 && abs(midP.y) < 1.0)
               {
                  if(role > 0.5 && !isLobby)
                  {
                     // Clean architectural server cabinets — smooth silhouettes, ZERO noisy blinking pixel speckles!
                     float rackCabinet = smoothstep(0.14, 0.26, frac(midP.x * 1.5 + 0.5))
                        * smoothstep(0.86, 0.74, frac(midP.x * 1.5 + 0.5))
                        * smoothstep(0.76, 0.64, midP.y);
                     float statusBar = exp(-pow((midP.y - 0.42) * 14.0, 2.0)) * rackCabinet;
                     float3 barCol = (heroHot > 0.5 || (role > 1.5 && role < 2.5)) ? uCrimson.rgb : heroCoreBlue;
                     float3 rackCol = float3(0.035, 0.042, 0.054) + barCol * statusBar * 0.45;
                     surfaceCol = lerp(surfaceCol, rackCol, rackCabinet * 0.68 * detailFade);
                  }
                  else
                  {
                     // Smooth soft desk & structural column silhouette
                     float deskMask = smoothstep(-0.28, -0.44, midP.y) * smoothstep(0.84, 0.66, abs(midP.x));
                     float pillarMask = smoothstep(0.66, 0.80, abs(midP.x)) * step(0.50, suiteSeed);
                     float occSil = saturate(deskMask + pillarMask);
                     surfaceCol *= (1.0 - occSil * 0.58 * detailFade);
                  }
               }
            }
         }

         // Smooth soft translucent roller shade at top of select panes (NO high-frequency venetian slat moire!)
         float blindSeed = HashInt(roomCell.x, roomCell.y, bldIdU, 6u);
         float blindDrop = (blindSeed > 0.62 && !isLobby) ? (0.28 + frac(blindSeed * 5.7) * 0.36) : 0.06;
         float inBlind = smoothstep(1.0 - blindDrop - 0.05, 1.0 - blindDrop + 0.05, uvPane.y);
         surfaceCol *= lerp(1.0, 0.42, inBlind);

         // Dark architectural unlit interior cavity
         float3 darkInterior = float3(0.014, 0.020, 0.030) * (0.58 + 0.42 * (1.0 - depthFrac));
         float brightness = 0.78 + 0.42 * HashInt(roomCell.x, roomCell.y, bldIdU, 7u);
         if(isLobby)
         {
            brightness *= 1.24;
         }
         else if(role > 1.5 && role < 2.5 && heroHot > 0.5)
         {
            brightness *= (1.0 + 0.08 * sin(time * 2.6 - wy * 0.10) + spike * 0.18);
         }

         // Smooth average room luminance for distant anti-aliased blending
         float3 avgLit = roomLightCol * 0.46 * brightness;
         float3 refinedLit = lerp(avgLit, surfaceCol * brightness, detailFade);
         return lerp(darkInterior, refinedLit, isLit);
      }

      float4 MainPS(PSIn input) : SV_TARGET
      {
         float3 wp = input.WorldPos;
         float wy = abs(wp.y);
         float3 Ngeo = SafeNormalize(input.Norm, float3(0.0, 1.0, 0.0));
         float mirrorY = uParams.x;
         float spike = uParams.y;
         float night = uParams.z;
         float time = uCamPosTime.w;
         float3 camPos = uCamPosTime.xyz;

         if(mirrorY < 0.0)
         {
            if(wp.y > 0.0)
            {
               discard;
            }
            Ngeo.y = -Ngeo.y;
         }

         float3 pEval = float3(wp.x, wy, wp.z);
         float3 camEval = mirrorY < 0.0 ? float3(camPos.x, -camPos.y, camPos.z) : camPos;
         float3 V = SafeNormalize(camEval - pEval, float3(0.0, 0.0, 1.0));
         float3 I = -V;
         float bldId = round(input.Meta.x);
         uint bldIdU = (uint)max(0.0, bldId);
         float role = input.Meta.y;
         float towerH = max(input.Meta.z, 1.0);
         float partType = input.Meta.w;
         float hNorm = saturate(wy / towerH);
         bool isViaduct = bldId >= 499.0;
         float isWall = step(abs(Ngeo.y), 0.55);

         float3 refUp = abs(Ngeo.y) < 0.92 ? float3(0.0, 1.0, 0.0) : float3(0.0, 0.0, 1.0);
         float3 T = SafeNormalize(cross(refUp, Ngeo), float3(1.0, 0.0, 0.0));
         float3 B = SafeNormalize(cross(Ngeo, T), float3(0.0, 1.0, 0.0));
         if(B.y < 0.0 && isWall > 0.5)
         {
            B = -B;
            T = -T;
         }

         float heroLoad = role > 0.5 ? GetHeroLoad(role) : 0.0;
         float heroHot = role > 0.5 ? GetHeroBottleneck(role) : 0.0;
         float archetype = HashInt(1, 0, bldIdU, 11u);

         float3 N = Ngeo;
         float3 albedo = lerp(float3(0.048, 0.056, 0.068), float3(0.074, 0.082, 0.094), archetype);
         float metallic = 0.62;
         float roughness = 0.36;
         float3 F0 = float3(0.04, 0.04, 0.04);
         float surfaceAO = 1.0;
         float3 emissive = float3(0.0, 0.0, 0.0);
         float3 glassInterior = float3(0.0, 0.0, 0.0);
         float glassMask = 0.0;

         if(isViaduct)
         {
            // Sleek dark brushed-titanium & smoked-carbon suspended mainframe optical bus rail chassis
            float seamCoord = input.Uv.x * 0.16;
            float seamFw = max(fwidth(seamCoord), 0.008);
            float seamFade = 1.0 - smoothstep(0.14, 0.48, seamFw);
            float seamDist = min(frac(seamCoord), 1.0 - frac(seamCoord));
            float jointLine = (1.0 - smoothstep(seamFw * 0.5, seamFw * 1.5 + 0.012, seamDist)) * seamFade;

            if(partType > 4.5)
            {
               // Precision side guide rail: brushed dark titanium with subtle hairline metallic rim highlight
               albedo = float3(0.032, 0.039, 0.050) * (1.0 - jointLine * 0.22);
               metallic = 0.92;
               roughness = 0.22;
               float edgeGlint = exp(-pow((input.Uv.y - 0.84) * 28.0, 2.0));
               emissive += lerp(uPrimary.rgb, float3(0.76, 0.88, 1.0), 0.55) * edgeGlint * 0.09;
            }
            else
            {
               // Ultra-slim dark anodized carbon-titanium optical channel spine
               albedo = float3(0.016, 0.021, 0.029) * (1.0 - jointLine * 0.28);
               metallic = 0.86;
               roughness = 0.28;
               surfaceAO *= (Ngeo.y < -0.25) ? 0.45 : 0.88;
            }
         }
         else if(partType > 4.5)
         {
            // Clean dark matte anodized steel architectural louvers & chiller penthouses (ZERO red patches!)
            float louverFreq = wy * 4.5;
            float louverFw = fwidth(louverFreq);
            float louverFade = 1.0 - smoothstep(0.18, 0.65, louverFw);
            float louverWave = sin(louverFreq * 6.28318) * louverFade;

            albedo = float3(0.026, 0.031, 0.039);
            metallic = 0.72;
            roughness = 0.42;
            surfaceAO *= (0.64 + 0.36 * saturate(louverWave * 0.5 + 0.5));
            N = normalize(Ngeo + B * (louverWave * 0.16));
         }
         else if(partType > 3.5)
         {
            // Dark structural steel lattice mast for offline nodes
            albedo = float3(0.050, 0.058, 0.068);
            metallic = 0.86;
            roughness = 0.34;
         }
         else if(partType > 0.5 || isWall < 0.5)
         {
            // Clean architectural corner pilasters, ledges, rooftop concrete & spires
            float lowTone = 0.92 + 0.14 * Noise2D((isWall > 0.5 ? float2(input.Uv.x, wy) : wp.xz) * 0.22 + bldId);
            if(isWall < 0.5)
            {
               albedo = float3(0.026, 0.030, 0.037) * lowTone;
               metallic = 0.06;
               roughness = lerp(0.42, 0.82, smoothstep(0.30, 0.75, lowTone));
            }
            else
            {
               bool isStoneFrame = archetype > 0.48 && archetype < 0.78 && role < 0.5;
               albedo = isStoneFrame
                  ? float3(0.048, 0.052, 0.060) * lowTone
                  : (uMetalBase.rgb * 1.45 + float3(0.024, 0.030, 0.040)) * lowTone;
               metallic = isStoneFrame ? 0.10 : 0.78;
               roughness = isStoneFrame ? 0.74 : 0.34;
            }
         }
         else
         {
            // MAIN CURTAIN-WALL FACADE: Analytical fwidth-antialiased mullions + smooth 3D Interior Mapping + smoked glass
            float floorH = (role > 0.5) ? 1.65 : lerp(1.55, 1.85, archetype);
            float bayW = (role > 0.5) ? 1.25 : lerp(1.08, 1.48, HashInt(2, 0, bldIdU, 13u));
            float2 grid = float2(input.Uv.x / bayW, wy / floorH);
            float2 cell = floor(grid);
            float2 f = frac(grid);

            // Analytical pixel-footprint derivatives for ZERO moire & ZERO shimmer at any distance!
            float2 fw = max(fwidth(grid), float2(0.002, 0.002));
            float maxFw = max(fw.x, fw.y);
            float mullionVis = 1.0 - smoothstep(0.28, 0.72, maxFw);
            float detailFade = 1.0 - smoothstep(0.14, 0.58, maxFw);

            float mullionW = (archetype < 0.42) ? 0.080 : ((archetype < 0.75) ? 0.135 : 0.095);
            float spandrelBot = (wy < 3.4) ? 0.07 : ((archetype < 0.42) ? 0.18 : 0.25);
            float spandrelTop = (archetype < 0.42) ? 0.92 : 0.89;

            float aaX = max(fw.x * 1.35, 0.018);
            float aaY = max(fw.y * 1.35, 0.018);
            float gx = smoothstep(mullionW - aaX, mullionW + aaX, f.x)
               * smoothstep(1.0 - mullionW + aaX, 1.0 - mullionW - aaX, f.x);
            float gy = smoothstep(spandrelBot - aaY, spandrelBot + aaY, f.y)
               * smoothstep(spandrelTop + aaY, spandrelTop - aaY, f.y);
            float heightBounds = smoothstep(0.35, 0.55, wy) * smoothstep(towerH - 0.55, towerH - 0.85, wy);

            // Area-weighted average glass ratio when sub-pixel so distant skyscrapers never alias or shimmer
            float avgGlassFrac = (1.0 - 2.0 * mullionW) * (spandrelTop - spandrelBot);
            glassMask = lerp(avgGlassFrac, gx * gy, mullionVis) * heightBounds;

            float2 uvPane = saturate(float2(
               (f.x - mullionW) / max(1.0 - 2.0 * mullionW, 0.1),
               (f.y - spandrelBot) / max(spandrelTop - spandrelBot, 0.1)));

            // Smooth subtle smoked-glass plate curvature faded cleanly with pixel footprint
            float pillowX = (uvPane.x - 0.5) * 0.012 * detailFade;
            float pillowY = (uvPane.y - 0.5) * 0.010 * detailFade;
            N = normalize(Ngeo + T * (pillowX * glassMask) + B * (pillowY * glassMask));

            bool stonePier = archetype >= 0.42 && archetype < 0.72 && role < 0.5;
            float3 frameAlbedo = stonePier
               ? float3(0.048, 0.052, 0.060)
               : (uMetalBase.rgb * 1.35 + float3(0.022, 0.028, 0.038));

            // Clean architectural dark smoked glass (#0B121B) with geometric specular AA roughness lift
            float3 smokedGlassAlbedo = float3(0.011, 0.018, 0.028);
            albedo = lerp(frameAlbedo, smokedGlassAlbedo, glassMask);
            metallic = lerp(stonePier ? 0.10 : 0.78, 0.04, glassMask);
            roughness = clamp(lerp(stonePier ? 0.72 : 0.34, 0.12, glassMask) + (1.0 - mullionVis) * 0.18, 0.12, 0.85);

            if(glassMask > 0.01)
            {
               int2 roomCell = int2((int)floor(cell.x * 0.5), (int)cell.y);
               float2 uvRoom = float2(frac(grid.x * 0.5), uvPane.y);
               glassInterior = EvaluateInteriorRoom(
                  uvRoom, uvPane, roomCell, bldIdU, role, wy, towerH, heroLoad, heroHot,
                  I, T, B, Ngeo, detailFade, time, spike);
            }
         }

         // Hero tower refined architectural light coves & optical docking port bezels (partType == 3)
         if(partType > 2.5 && partType < 3.5)
         {
            bool isStandbyHero = (role > 0.5) && (heroLoad <= 0.005) && (heroHot < 0.5);
            albedo = float3(0.045, 0.054, 0.066);
            metallic = 0.88;
            roughness = 0.24;

            // Soft recessed cove bevel along grazing edges so strips read as architectural fixtures, not flat neon bars
            float coveSoft = 0.55 + 0.45 * pow(max(dot(Ngeo, V), 1e-5), 0.6);
            if(isStandbyHero)
            {
               emissive += uPrimary.rgb * 0.08 * coveSoft;
            }
            else if(role < 1.5 && heroHot < 0.5)
            {
               float pulse = 0.92 + 0.08 * sin(time * 1.8 - wy * 0.08);
               emissive += lerp(uPrimary.rgb, float3(0.75, 0.92, 1.0), 0.45) * 0.42 * pulse * coveSoft;
            }
            else if(role < 2.5 || heroHot > 0.5)
            {
               float pulse = 0.92 + 0.12 * sin(time * 2.8 - wy * 0.10) + spike * 0.22;
               emissive += lerp(uCrimson.rgb, float3(1.0, 0.42, 0.16), 0.35) * 0.58 * pulse * coveSoft;
            }
            else if(role < 3.5)
            {
               emissive += uSecondary.rgb * 0.44 * coveSoft;
            }
            else
            {
               emissive += lerp(uAmber.rgb, uPrimary.rgb, 0.30) * 0.44 * coveSoft;
            }
         }
         else if(partType > 1.5 && partType < 2.5)
         {
            // Dark structural steel aviation mast with crisp red beacon ONLY at the top tip
            albedo = float3(0.032, 0.038, 0.046);
            metallic = 0.88;
            roughness = 0.30;
            float topTip = smoothstep(0.94, 1.0, saturate(wy / (towerH + 14.0)));
            float beaconPulse = 0.50 + 0.50 * sin(time * 2.2 + bldId * 1.7);
            emissive += float3(1.0, 0.14, 0.06) * topTip * 1.35 * beaconPulse;
         }

         float canyonAO = lerp(0.32, 1.0, smoothstep(0.0, 24.0, wy));
         float totalAO = surfaceAO * canyonAO;

         float3 dielectricF0 = lerp(float3(0.04, 0.04, 0.04), float3(0.06, 0.068, 0.078), glassMask);
         F0 = lerp(dielectricF0, albedo, metallic);

         float NdotV = max(dot(N, V), 0.001);
         float3 R = reflect(-V, N);

         float3 F_env = FresnelSchlickRoughness(NdotV, F0, roughness);
         float specAtten = (1.0 - roughness * 0.76);
         float3 envSpec = SampleNightEnv(R, roughness, time) * F_env * specAtten * lerp(0.78, 1.42, glassMask);
         float3 envDiff = SampleNightEnv(N, 0.94, time) * (1.0 - F_env) * (1.0 - metallic) * albedo;

         float3 col = (envDiff * 0.65 + envSpec) * totalAO;

         float3 keyDir = normalize(float3(0.32, 0.72, 0.62));
         float3 rimDir = normalize(float3(-0.62, 0.38, -0.58));
         col += EvalPbrDirect(N, V, keyDir, float3(0.44, 0.54, 0.74) * 1.05, albedo, metallic, roughness, F0) * totalAO;
         col += EvalPbrDirect(N, V, rimDir, float3(0.14, 0.22, 0.34) * 0.72, albedo, metallic, roughness, F0) * totalAO;

         float bounceAtten = exp(-wy * 0.038);
         col += EvalPbrDirect(N, V, float3(0.0, -1.0, 0.0), float3(0.16, 0.15, 0.18) * bounceAtten, albedo, metallic, roughness, F0);

         // Subtle physically-shaded hero spire point-light spill
         float spillScale = isViaduct ? 0.28 : 0.72;

         float3 dWS = float3(0.0, 32.0, 0.0) - pEval;
         float attWS = 1.0 / (1.0 + dot(dWS, dWS) * 0.00072);
         col += EvalPbrDirect(N, V, SafeNormalize(dWS, float3(0.0, 1.0, 0.0)), uPrimary.rgb * (1.25 * attWS * spillScale), albedo, metallic, roughness, F0);

         float3 dDH = float3(-66.0, 34.0, -18.0) - pEval;
         float attDH = 1.0 / (1.0 + dot(dDH, dDH) * 0.00050);
         float dhIntensity = max(0.08, uHeroLoads0.y * 0.70 + uHeroLoads1.z * 0.75);
         float dhPulse = (1.0 + 0.08 * sin(time * 2.8) + spike * 0.24) * dhIntensity;
         col += EvalPbrDirect(N, V, SafeNormalize(dDH, float3(0.0, 1.0, 0.0)), uCrimson.rgb * (1.65 * attDH * dhPulse), albedo, metallic, roughness, F0);

         float3 dGR = float3(64.0, 28.0, -16.0) - pEval;
         float attGR = 1.0 / (1.0 + dot(dGR, dGR) * 0.00078);
         float grIntensity = max(0.08, uHeroLoads0.z * 0.75);
         col += EvalPbrDirect(N, V, SafeNormalize(dGR, float3(0.0, 1.0, 0.0)), uSecondary.rgb * (1.20 * attGR * grIntensity), albedo, metallic, roughness, F0);

         // Physically composite 3D interior room behind dark smoked architectural glass
         if(glassMask > 0.01)
         {
            float3 glassTint = float3(0.84, 0.86, 0.90);
            float3 glassTrans = (1.0 - F_env) * glassTint;
            col += glassInterior * glassTrans * glassMask * (1.0 - night * 0.16);
         }

         col += emissive * (1.0 - night * 0.15);

         // Smooth aerial perspective night haze
         float dist = length(camPos - wp);
         float distFog = 1.0 - exp(-pow(max(dist * 0.0030, 1e-5), 1.70));
         float heightFog = exp(-wy * 0.068) * (1.0 - exp(-dist * 0.0058)) * 0.32;
         float fogAmt = min(saturate(distFog + heightFog), 0.94);

         float3 fogCol = uFogColor.rgb * 1.12;
         fogCol += uCrimson.rgb * 0.045 * exp(-length(wp.xz - float2(-66.0, -18.0)) * 0.028) * dhIntensity * (1.0 + spike * 0.26);
         fogCol += uPrimary.rgb * 0.028 * exp(-length(wp.xz) * 0.028);
         fogCol += uSecondary.rgb * 0.022 * exp(-length(wp.xz - float2(64.0, -16.0)) * 0.032) * grIntensity;
         fogCol *= (1.0 - night * 0.24);

         col = lerp(col, fogCol, fogAmt);
         return float4(SanitizeHdr(col, 2.2), 1.0);
      }
      """;

   public const string FloorVertexSource = """
      cbuffer FloorConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosTime;
         float4 uParams;      // x = spike, y = night, z = unused, w = unused
         float4 uFloorBase;
         float4 uSkyHorizon;
         float4 uFogColor;
         float4 uPrimary;
         float4 uBright;
         float4 uSecondary;
         float4 uAmber;
         float4 uCrimson;
      };

      struct VSIn
      {
         float3 Pos : POSITION;
      };

      struct VSOut
      {
         float4 Pos      : SV_POSITION;
         float3 WorldPos : TEXCOORD0;
         float4 ClipPos  : TEXCOORD1;
      };

      VSOut MainVS(VSIn input)
      {
         VSOut o;
         o.WorldPos = input.Pos;
         o.ClipPos = mul(float4(input.Pos, 1.0), uVP);
         o.Pos = o.ClipPos;
         return o;
      }
      """;

   public const string FloorPixelSource = """
      cbuffer FloorConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosTime;
         float4 uParams;      // x = spike, y = night, z = unused, w = unused
         float4 uFloorBase;
         float4 uSkyHorizon;
         float4 uFogColor;
         float4 uPrimary;
         float4 uBright;
         float4 uSecondary;
         float4 uAmber;
         float4 uCrimson;
      };

      Texture2D uReflTex : register(t0);
      SamplerState uLinearClamp : register(s0);

      struct PSIn
      {
         float4 Pos      : SV_POSITION;
         float3 WorldPos : TEXCOORD0;
         float4 ClipPos  : TEXCOORD1;
      };

      float Hash21(float2 p)
      {
         p = frac(p * float2(234.34, 435.345));
         p += dot(p, p + 34.23);
         return frac(p.x * p.y);
      }

      float VNoise(float2 p)
      {
         float2 i = floor(p);
         float2 f = frac(p);
         f = f * f * (3.0 - 2.0 * f);
         return lerp(
            lerp(Hash21(i), Hash21(i + float2(1.0, 0.0)), f.x),
            lerp(Hash21(i + float2(0.0, 1.0)), Hash21(i + float2(1.0, 1.0)), f.x),
            f.y);
      }

      float PcbTrace(float2 p)
      {
         float2 fw = fwidth(p);
         float fade = 1.0 - smoothstep(0.18, 0.65, max(fw.x, fw.y));
         float2 cell = floor(p);
         float2 f = frac(p) - 0.5;
         float r = Hash21(cell);
         float d = 1.0;
         if(r < 0.34)
         {
            d = min(abs(f.x), abs(f.y));
         }
         else if(r < 0.68)
         {
            d = abs(f.x + f.y) * 0.7071;
         }
         else
         {
            d = abs(f.x - f.y) * 0.7071;
         }
         float aa = max(max(fw.x, fw.y) * 1.2, 0.025);
         float lineVal = smoothstep(0.045 + aa, 0.012, d);
         float padVal = smoothstep(0.10 + aa, 0.05, length(f)) * step(0.74, r);
         return max(lineVal, padVal) * fade;
      }

      float4 MainPS(PSIn input) : SV_TARGET
      {
         float2 xz = input.WorldPos.xz;
         float3 camPos = uCamPosTime.xyz;
         float time = uCamPosTime.w;
         float spike = uParams.x;
         float night = uParams.y;

         float3 V = normalize(camPos - input.WorldPos);
         float dist = length(camPos - input.WorldPos);

         // Smooth rain-slicked dark basalt / wet obsidian slate normal & puddle mask
         float n1 = VNoise(xz * 0.14);
         float n2 = VNoise(xz * 0.42 + float2(14.3, -9.1));
         float puddle = smoothstep(0.32, 0.74, n1 * 0.68 + n2 * 0.32);

         float eps = 0.32;
         float hL = VNoise((xz + float2(-eps, 0.0)) * 0.65);
         float hR = VNoise((xz + float2(eps, 0.0)) * 0.65);
         float hD = VNoise((xz + float2(0.0, -eps)) * 0.65);
         float hU = VNoise((xz + float2(0.0, eps)) * 0.65);
         float dampAmp = lerp(0.11, 0.015, puddle);
         float3 N = normalize(float3((hL - hR) * dampAmp, 1.0, (hD - hU) * dampAmp));
         float NdotV = max(dot(N, V), 0.001);

         float2 ndc = input.ClipPos.xy / max(input.ClipPos.w, 1e-5);
         float2 screenUv = float2(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5);
         float rippleFade = exp(-dist * 0.012);
         float2 ripple = float2(N.x, N.z) * lerp(0.0065, 0.0020, puddle) * rippleFade;
         float blurOff = lerp(0.0095, 0.0038, puddle);
         float diagOff = blurOff * 0.7071;

         float3 refl = uReflTex.Sample(uLinearClamp, clamp(screenUv + ripple, 0.002, 0.998)).rgb * 0.24
            + uReflTex.Sample(uLinearClamp, clamp(screenUv + ripple + float2(blurOff, 0.0), 0.002, 0.998)).rgb * 0.11
            + uReflTex.Sample(uLinearClamp, clamp(screenUv + ripple - float2(blurOff, 0.0), 0.002, 0.998)).rgb * 0.11
            + uReflTex.Sample(uLinearClamp, clamp(screenUv + ripple + float2(0.0, blurOff), 0.002, 0.998)).rgb * 0.11
            + uReflTex.Sample(uLinearClamp, clamp(screenUv + ripple - float2(0.0, blurOff), 0.002, 0.998)).rgb * 0.11
            + uReflTex.Sample(uLinearClamp, clamp(screenUv + ripple + float2(diagOff, diagOff), 0.002, 0.998)).rgb * 0.08
            + uReflTex.Sample(uLinearClamp, clamp(screenUv + ripple + float2(-diagOff, diagOff), 0.002, 0.998)).rgb * 0.08
            + uReflTex.Sample(uLinearClamp, clamp(screenUv + ripple + float2(diagOff, -diagOff), 0.002, 0.998)).rgb * 0.08
            + uReflTex.Sample(uLinearClamp, clamp(screenUv + ripple + float2(-diagOff, -diagOff), 0.002, 0.998)).rgb * 0.08;
         if(any(isnan(refl)) || any(isinf(refl)))
         {
            refl = float3(0.0, 0.0, 0.0);
         }
         refl = min(max(refl, 0.0), 1.25);

         // Soft dark wet-obsidian sheen (restrained reflection gain so upside-down mirror towers stay subtle and realistic)
         float f0 = lerp(0.020, 0.040, puddle);
         float fresnel = f0 + (1.0 - f0) * pow(max(1.0 - NdotV, 1e-5), 4.0);
         float reflGain = lerp(0.16, 0.38, puddle) * exp(-dist * 0.0032);
         float3 baseSlate = uFloorBase.rgb * 0.72 * (0.90 + 0.18 * n2);
         float3 col = baseSlate + refl * saturate(fresnel * 1.15 + puddle * 0.10) * reflGain;

         float3 moonDir = normalize(float3(0.32, 0.72, 0.62));
         float3 H = normalize(moonDir + V);
         float wetSpec = pow(max(dot(N, H), 1e-5), lerp(24.0, 90.0, puddle)) * lerp(0.06, 0.22, puddle);
         col += float3(0.24, 0.32, 0.44) * wetSpec;

         float detailFade = exp(-dist * 0.0110);
         float traceA = PcbTrace(xz * 0.28);
         float busPulse = 0.68 + 0.32 * sin(xz.y * 0.18 - time * 2.2 + xz.x * 0.09);
         float dhNear = exp(-length(xz - float2(-66.0, -18.0)) * 0.024);
         float grNear = exp(-length(xz - float2(64.0, -16.0)) * 0.026);
         float3 traceCol = lerp(uPrimary.rgb * 0.48, uAmber.rgb * 0.50, step(0.62, Hash21(floor(xz * 0.14))));
         traceCol = lerp(traceCol, uCrimson.rgb * 0.75, dhNear * 0.65);
         traceCol = lerp(traceCol, uSecondary.rgb * 0.65, grNear * 0.55);

         col += traceCol * traceA * 0.15 * busPulse * detailFade * (0.45 + puddle * 0.55);

         col += uCrimson.rgb * exp(-length(xz - float2(-66.0, -18.0)) * 0.036) * (0.11 + spike * 0.08) * (0.35 + 0.65 * puddle);
         col += uBright.rgb * exp(-length(xz) * 0.044) * 0.10 * (0.35 + 0.65 * puddle);
         col += uSecondary.rgb * exp(-length(xz - float2(64.0, -16.0)) * 0.048) * 0.07 * (0.35 + 0.65 * puddle);

         float fogAmt = saturate(1.0 - exp(-pow(max(dist * 0.0044, 1e-5), 1.55)));
         fogAmt = max(fogAmt, smoothstep(300.0, 580.0, length(xz)));
         float3 fogCol = uSkyHorizon.rgb * 1.32 * (1.0 - night * 0.28);
         col = lerp(col, fogCol, fogAmt);

         return float4(min(max(col, 0.0), 1.8), 1.0);
      }
      """;

   public const string HighwayVertexSource = """
      cbuffer HighwayConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosTime;
         float4 uParams;      // x = mirrorY, y = spike, z = night, w = bottleneckBoost
         float4 uPrimary;
         float4 uBright;
         float4 uSecondary;
         float4 uAmber;
         float4 uCrimson;
         float4 uFogColor;
      };

      struct VSIn
      {
         float3 Pos       : POSITION;
         float2 Uv        : TEXCOORD0;
         float  RouteU    : TEXCOORD1;
         float  LaneType  : TEXCOORD2;
         float  Congested : TEXCOORD3;
         float  IsConduit : TEXCOORD4;
      };

      struct VSOut
      {
         float4 Pos       : SV_POSITION;
         float3 WorldPos  : TEXCOORD0;
         float2 Uv        : TEXCOORD1;
         float4 RibbonInfo: TEXCOORD2; // x=routeU, y=laneType, z=congested, w=isConduit
      };

      VSOut MainVS(VSIn input)
      {
         float3 p = input.Pos;
         if(uParams.x < 0.0)
         {
            p.y = -p.y;
         }

         VSOut o;
         o.WorldPos = p;
         o.Uv = input.Uv;
         o.RibbonInfo = float4(input.RouteU, input.LaneType, input.Congested, input.IsConduit);
         o.Pos = mul(float4(p, 1.0), uVP);
         return o;
      }
      """;

   public const string HighwayPixelSource = """
      cbuffer HighwayConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosTime;
         float4 uParams;      // x = mirrorY, y = spike, z = night, w = bottleneckBoost
         float4 uPrimary;
         float4 uBright;
         float4 uSecondary;
         float4 uAmber;
         float4 uCrimson;
         float4 uFogColor;
      };

      struct PSIn
      {
         float4 Pos       : SV_POSITION;
         float3 WorldPos  : TEXCOORD0;
         float2 Uv        : TEXCOORD1;
         float4 RibbonInfo: TEXCOORD2;
      };

      float Hash21Stream(float2 p)
      {
         p = frac(p * float2(127.1, 311.7));
         p += dot(p, p + 34.5);
         return frac(p.x * p.y);
      }

      float StreamNoise(float2 p)
      {
         float2 i = floor(p);
         float2 f = frac(p);
         f = f * f * (3.0 - 2.0 * f);
         return lerp(
            lerp(Hash21Stream(i), Hash21Stream(i + float2(1.0, 0.0)), f.x),
            lerp(Hash21Stream(i + float2(0.0, 1.0)), Hash21Stream(i + float2(1.0, 1.0)), f.x),
            f.y);
      }

      float4 MainPS(PSIn input) : SV_TARGET
      {
         float x = input.Uv.x;
         float s = input.Uv.y;
         float u = input.RibbonInfo.x;
         float laneType = input.RibbonInfo.y;
         float congested = input.RibbonInfo.z;
         float isConduit = input.RibbonInfo.w;

         float time = uCamPosTime.w;
         float mirrorY = uParams.x;
         float spike = uParams.y;
         float night = uParams.z;
         float bottleneckBoost = uParams.w;

         float congFactor = saturate(congested * bottleneckBoost) * smoothstep(0.38, 0.94, u);
         float dist = length(uCamPosTime.xyz - input.WorldPos);
         float distFade = exp(-dist * 0.0034);
         float termFade = smoothstep(0.0, 0.14, u) * smoothstep(1.0, 0.86, u);

         // Whisper-delicate, semi-transparent, unstructured gossamer energy stream (ZERO rigid lanes, ZERO solid rails!)
         float d = (x - 0.5) * 2.0; // -1..+1 across soft translucent ribbon
         float softEdge = smoothstep(1.0, 0.12, abs(d));
         float veil = exp(-d * d * 3.8) * softEdge;
         float coreWhisper = exp(-d * d * 14.0) * 0.36 * softEdge;

         // Organic, unstructured flowing drift wisps along the connection
         float flowSpeed = (isConduit > 0.5 ? 2.4 : 1.8) * (1.0 - congFactor * 0.45);
         float wispA = StreamNoise(float2(d * 1.45 + sin(s * 0.035 - time * 0.55) * 0.35, s * 0.055 - time * flowSpeed));
         float wispB = StreamNoise(float2(d * 2.40 - cos(s * 0.048 + time * 0.42) * 0.30, s * 0.110 - time * (flowSpeed * 1.45) + 7.3));
         float organicMod = smoothstep(0.18, 0.88, wispA * 0.62 + wispB * 0.38);

         float3 streamCol = lerp(uPrimary.rgb, float3(0.76, 0.90, 1.0), 0.30);
         if(laneType > 0.5 && laneType < 1.5)
         {
            streamCol = lerp(uSecondary.rgb, uPrimary.rgb, 0.42);
         }
         else if(laneType > 1.5)
         {
            streamCol = lerp(uAmber.rgb * 0.88, uCrimson.rgb * 1.10, congFactor);
         }

         float mirrorScale = mirrorY < 0.0 ? 0.36 : 1.0;
         float profile = (veil * (0.30 + 0.60 * organicMod) + coreWhisper * (0.38 + 0.62 * organicMod));
         float alpha = saturate(profile * termFade * distFade * (isConduit > 0.5 ? 0.28 : 0.20) * mirrorScale);
         if(alpha < 0.003)
         {
            discard;
         }

         float3 col = streamCol * profile * (isConduit > 0.5 ? 0.38 : 0.26) * termFade * distFade * mirrorScale;
         col *= (1.0 + spike * 0.14) * (1.0 - night * 0.22);
         col = min(max(col, 0.0), 0.65);
         return float4(col, alpha);
      }
      """;

   public const string PacketVertexSource = """
      cbuffer PacketConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosMirror; // xyz = camPos, w = mirrorY
      };

      struct VSIn
      {
         float2 Quad   : POSITION;
         float3 IPos   : TEXCOORD0;
         float3 ITan   : TEXCOORD1;
         float2 ISize  : TEXCOORD2;
         float4 IColor : TEXCOORD3;
      };

      struct VSOut
      {
         float4 Pos   : SV_POSITION;
         float2 Local : TEXCOORD0;
         float4 Color : TEXCOORD1;
         float  Dist  : TEXCOORD2;
      };

      VSOut MainVS(VSIn input)
      {
         float3 p = input.IPos;
         float3 t = normalize(input.ITan);
         if(uCamPosMirror.w < 0.0)
         {
            p.y = -p.y;
            t.y = -t.y;
         }

         float3 camPos = uCamPosMirror.xyz;
         float3 toCam = normalize(camPos - p);
         float3 side = cross(t, toCam);
         float sl = length(side);
         side = sl > 1e-4 ? (side / sl) : float3(1.0, 0.0, 0.0);

         float3 wp = p + t * (input.Quad.y * input.ISize.x * 0.5) + side * (input.Quad.x * input.ISize.y);
         VSOut o;
         o.Local = input.Quad;
         o.Color = input.IColor;
         o.Dist = length(camPos - wp);
         o.Pos = mul(float4(wp, 1.0), uVP);
         return o;
      }
      """;

   public const string PacketPixelSource = """
      struct PSIn
      {
         float4 Pos   : SV_POSITION;
         float2 Local : TEXCOORD0;
         float4 Color : TEXCOORD1;
         float  Dist  : TEXCOORD2;
      };

      float4 MainPS(PSIn input) : SV_TARGET
      {
         // Delicate, semi-transparent drifting optical data pulse mote (soft feathered tail, never blinding!)
         float u = input.Local.y * 0.5 + 0.5;
         float tail = pow(max(smoothstep(0.0, 0.88, u), 1e-5), 2.1) * smoothstep(1.0, 0.86, u);
         float head = exp(-pow((u - 0.86) * 8.5, 2.0));
         float acrossCore = exp(-pow(input.Local.x * 3.4, 2.0));
         float acrossHalo = exp(-pow(input.Local.x * 1.8, 2.0));
         float edgeFeather = smoothstep(1.0, 0.45, abs(input.Local.x)) * smoothstep(1.0, 0.72, abs(input.Local.y));

         float core = (tail * 0.48 * acrossCore + head * 0.76 * acrossHalo) * edgeFeather;
         float distFade = exp(-input.Dist * 0.0028);
         float3 col = lerp(input.Color.rgb, float3(0.92, 0.96, 1.0), head * acrossCore * 0.42) * input.Color.a * core * distFade * 0.56;
         col = min(max(col, 0.0), 1.05);
         float alpha = saturate(core * distFade * 0.46);
         if(alpha < 0.004)
         {
            discard;
         }
         return float4(col, alpha);
      }
      """;

   public const string FxVertexSource = """
      cbuffer FxConstants : register(b0)
      {
         row_major float4x4 uVP;
         row_major float4x4 uModel;
         float4 uParams;   // x = mirrorY, y = time, z = spike, w = param
         float4 uColorA;   // rgb = colorA, w = fxType (0..4)
         float4 uColorB;   // rgb = colorB, w = fadeScale (0..1)
         float4 uCamPos;   // xyz = camera world position, w = unused
      };

      struct VSIn
      {
         float3 Pos : POSITION;
         float2 Uv  : TEXCOORD0;
      };

      struct VSOut
      {
         float4 Pos      : SV_POSITION;
         float2 Uv       : TEXCOORD0;
         float3 WorldPos : TEXCOORD1;
      };

      VSOut MainVS(VSIn input)
      {
         float4 wp = mul(float4(input.Pos, 1.0), uModel);
         if(uParams.x < 0.0)
         {
            wp.y = -wp.y;
         }

         VSOut o;
         o.WorldPos = wp.xyz;
         o.Uv = input.Uv;
         o.Pos = mul(wp, uVP);
         return o;
      }
      """;

   public const string FxPixelSource = """
      cbuffer FxConstants : register(b0)
      {
         row_major float4x4 uVP;
         row_major float4x4 uModel;
         float4 uParams;   // x = mirrorY, y = time, z = spike, w = param
         float4 uColorA;   // rgb = colorA, w = fxType (0..4)
         float4 uColorB;   // rgb = colorB, w = fadeScale (0..1)
         float4 uCamPos;   // xyz = camera world position, w = unused
      };

      struct PSIn
      {
         float4 Pos      : SV_POSITION;
         float2 Uv       : TEXCOORD0;
         float3 WorldPos : TEXCOORD1;
      };

      float Hash21(float2 p)
      {
         p = frac(p * float2(127.1, 311.7));
         p += dot(p, p + 34.5);
         return frac(p.x * p.y);
      }

      float Noise2D(float2 p)
      {
         float2 i = floor(p);
         float2 f = frac(p);
         f = f * f * (3.0 - 2.0 * f);
         return lerp(
            lerp(Hash21(i), Hash21(i + float2(1.0, 0.0)), f.x),
            lerp(Hash21(i + float2(0.0, 1.0)), Hash21(i + float2(1.0, 1.0)), f.x),
            f.y);
      }

      float Fbm4(float2 p)
      {
         float v = 0.0;
         float a = 0.5;
         [unroll]
         for(int i = 0; i < 4; i++)
         {
            v += a * Noise2D(p);
            p *= 2.05;
            a *= 0.5;
         }
         return v;
      }

      float4 MainPS(PSIn input) : SV_TARGET
      {
         float2 p = input.Uv * 2.0 - 1.0;
         float r = length(p);
         float ang = atan2(p.y, p.x);
         float time = uParams.y;
         float spike = uParams.z;
         float param = uParams.w;
         int fxType = (int)(uColorA.w + 0.5);

         if(fxType == 0)
         {
            if(r > 1.0 || r < 0.16)
            {
               discard;
            }
            float spin = time * (0.95 + spike * 0.55) + param * 2.1;
            float sw = Fbm4(float2(ang * 2.5 - spin + r * 4.5, r * 6.0 - time * 1.1));
            float sw2 = Fbm4(float2(ang * 5.0 + spin * 1.4 - r * 3.0, r * 9.0 + time * 0.8));

            float ring1 = exp(-pow((r - 0.34) * 18.0, 2.0));
            float ring2 = exp(-pow((r - 0.62) * 14.0, 2.0));
            float ring3 = exp(-pow((r - 0.86) * 13.0, 2.0));
            float waveR = frac(time * (0.28 + spike * 0.14) + param * 0.33);
            float pulseRing = exp(-pow((r - (0.24 + waveR * 0.72)) * 22.0, 2.0)) * (1.0 - waveR);

            float arcs = smoothstep(0.28, 0.82, sw * 0.68 + sw2 * 0.42);
            float body = (ring1 * 1.20 + ring2 * 1.00 + ring3 * 0.72 + pulseRing * 1.25) * (0.50 + 0.80 * arcs);
            float halo = smoothstep(1.0, 0.28, r) * smoothstep(0.16, 0.35, r) * sw * 0.36;

            float fade = saturate(uColorB.w);
            float smoothFade = fade * fade * (3.0 - 2.0 * fade);
            float intensity = (body + halo) * (0.72 + spike * 0.30) * smoothFade;
            float3 col = min(lerp(uColorA.rgb, uColorB.rgb, saturate(ring1 * 0.40 + pulseRing * 0.55 + sw2 * 0.22)) * intensity * 0.92, 1.55);
            float alpha = saturate(intensity * 0.62);
            if(alpha < 0.004)
            {
               discard;
            }
            return float4(col, alpha);
         }

         if(fxType == 1)
         {
            if(r > 1.0 || r < 0.42)
            {
               discard;
            }
            float a = ang + time * (0.42 + param * 0.22);
            float rMain = exp(-pow((r - 0.82) * 42.0, 2.0));
            float rSub = exp(-pow((r - 0.68) * 55.0, 2.0)) * 0.58;
            float segMask = smoothstep(-0.3, 0.6, sin(a * 3.0 + param * 2.0)) * 0.65 + 0.35;
            float val = (rMain + rSub) * segMask;
            float3 col = min(lerp(uColorA.rgb, uColorB.rgb, rMain) * val * 1.15, 1.45);
            if(val < 0.015)
            {
               discard;
            }
            return float4(col, saturate(val * 0.78));
         }

         if(fxType == 2)
         {
            float horizFade = pow(max(1e-5, 1.0 - abs(p.x)), 2.2);
            float vertFade = smoothstep(0.0, 0.28, input.Uv.y) * pow(max(1e-5, 1.0 - input.Uv.y), 1.35);
            float rayTex = 0.72 + 0.28 * Noise2D(float2(input.Uv.x * 4.5 + param * 3.1, input.Uv.y * 2.2 - time * 0.05));
            float val = horizFade * vertFade * rayTex * param;
            if(val < 0.003)
            {
               discard;
            }
            return float4(min(uColorA.rgb * val * 0.30, 0.8), saturate(val * 0.30));
         }

         if(fxType == 3)
         {
            if(r > 1.0)
            {
               discard;
            }
            float distToCam = length(input.WorldPos - uCamPos.xyz);
            float camFade = smoothstep(38.0, 90.0, distToCam);
            float radFade = pow(max(1e-5, 1.0 - r), 2.4);
            float wisp = Fbm4(input.Uv * 3.0 + float2(time * 0.022 + param * 4.7, -time * 0.012));
            float density = radFade * smoothstep(0.24, 0.86, wisp) * 0.11 * camFade;
            if(density < 0.003)
            {
               discard;
            }
            return float4(min(uColorA.rgb * density, 0.6), density);
         }

         if(r > 1.0)
         {
            discard;
         }
         float pulse = 0.65 + 0.35 * sin(time * 2.6);
         float core = exp(-r * r * 72.0) * 1.15;
         float haloB = exp(-r * 6.5) * 0.42;
         float streak = exp(-abs(p.y) * 32.0) * exp(-abs(p.x) * 4.2) * 0.28;
         float beaconVal = (core + haloB + streak) * pulse;
         float3 beaconCol = min(lerp(uColorA.rgb, float3(1.0, 0.62, 0.54), saturate(core * 0.35)) * beaconVal, 1.45);
         return float4(beaconCol, saturate(beaconVal * 0.85));
      }
      """;

   public const string BrightPassPixelSource = """
      Texture2D uScene : register(t0);
      SamplerState uLinearClamp : register(s0);

      struct PSIn
      {
         float4 Pos : SV_POSITION;
         float2 Uv  : TEXCOORD0;
      };

      float4 MainPS(PSIn input) : SV_TARGET
      {
         float3 c = uScene.Sample(uLinearClamp, input.Uv).rgb;
         if(any(isnan(c)) || any(isinf(c)))
         {
            return float4(0.0, 0.0, 0.0, 1.0);
         }
         c = min(max(c, 0.0), 2.2);
         float lum = dot(c, float3(0.2126, 0.7152, 0.0722));
         float knee = 0.22;
         float thresh = 0.88;
         float rq = clamp(lum - thresh + knee, 0.0, 2.0 * knee);
         rq = (rq * rq) / (4.0 * knee + 1e-4);
         float w = max(rq, lum - thresh) / max(lum, 1e-4);
         return float4(min(c * max(w, 0.0), 1.4), 1.0);
      }
      """;

   public const string BlurPixelSource = """
      cbuffer BlurConstants : register(b0)
      {
         float4 uDir; // xy = blur step direction
      };

      Texture2D uTex : register(t0);
      SamplerState uLinearClamp : register(s0);

      struct PSIn
      {
         float4 Pos : SV_POSITION;
         float2 Uv  : TEXCOORD0;
      };

      float4 MainPS(PSIn input) : SV_TARGET
      {
         static const float w[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };
         float3 sum = uTex.Sample(uLinearClamp, input.Uv).rgb * w[0];
         [unroll]
         for(int i = 1; i < 5; i++)
         {
            float2 off = uDir.xy * (float)i;
            sum += uTex.Sample(uLinearClamp, input.Uv + off).rgb * w[i];
            sum += uTex.Sample(uLinearClamp, input.Uv - off).rgb * w[i];
         }
         return float4(sum, 1.0);
      }
      """;

   public const string CompositePixelSource = """
      cbuffer CompositeConstants : register(b0)
      {
         float4 uParams;        // x = time, y = night, z = luminanceScale, w = hdrPeakScale (0 = SDR, >0 = scRGB linear HDR peak)
         float4 uResolution;    // xy = width, height, z = hdrPaperWhiteScale, w = unused
         float4 uVirtualUvRect; // xy = virtual UV offset, zw = virtual UV scale (for seamless multi-monitor vignette/CA)
      };

      Texture2D uScene      : register(t0);
      Texture2D uBloomTight : register(t1);
      Texture2D uBloomWide  : register(t2);
      SamplerState uLinearClamp : register(s0);

      struct PSIn
      {
         float4 Pos : SV_POSITION;
         float2 Uv  : TEXCOORD0;
      };

      float3 AcesFilm(float3 x)
      {
         const float a = 2.51;
         const float b = 0.03;
         const float c = 2.43;
         const float d = 0.59;
         const float e = 0.14;
         return saturate((x * (a * x + b)) / (x * (c * x + d) + e));
      }

      // Extended-range HDR filmic tone mapper preserving exact linear midtones and specular highlights up to peakNits/80
      float3 HdrFilmicToneMap(float3 x, float paperWhite, float peak)
      {
         float3 baseLinear = AcesFilm(x) * paperWhite;
         float lum = dot(x, float3(0.2126, 0.7152, 0.0722));
         float excess = max(0.0, lum - 0.85);
         float boost = (excess / (1.0 + excess * 0.45)) * max(0.0, peak - paperWhite);
         float3 chroma = x / max(lum, 1e-4);
         return min(baseLinear + chroma * boost, float3(peak, peak, peak));
      }

      // Temporal-free interleaved gradient noise purely to eliminate 8-bit banding with ZERO static flicker
      float InterleavedDither(float2 pixelPos)
      {
         float3 magic = float3(0.06711056, 0.00583715, 52.9829189);
         return frac(magic.z * frac(dot(pixelPos, magic.xy))) - 0.5;
      }

      float4 MainPS(PSIn input) : SV_TARGET
      {
         float2 virtualUv = uVirtualUvRect.xy + input.Uv * uVirtualUvRect.zw;
         float2 centered = virtualUv - 0.5;
         float r2 = dot(centered, centered);
         float2 caOff = centered * (0.0014 * r2);

         float3 hdr;
         hdr.r = uScene.Sample(uLinearClamp, input.Uv + caOff).r;
         hdr.g = uScene.Sample(uLinearClamp, input.Uv).g;
         hdr.b = uScene.Sample(uLinearClamp, input.Uv - caOff).b;

         float3 bloom = uBloomTight.Sample(uLinearClamp, input.Uv).rgb * 0.16
            + uBloomWide.Sample(uLinearClamp, input.Uv).rgb * 0.18;

         if(any(isnan(hdr)) || any(isinf(hdr)))
         {
            hdr = float3(0.0, 0.0, 0.0);
         }
         if(any(isnan(bloom)) || any(isinf(bloom)))
         {
            bloom = float3(0.0, 0.0, 0.0);
         }

         float hdrPeak = uParams.w;
         float hdrClamp = hdrPeak > 0.5 ? 6.0 : 3.0;
         float bloomClamp = hdrPeak > 0.5 ? 2.4 : 1.2;
         float3 col = min(max(hdr, 0.0), hdrClamp) + min(max(bloom, 0.0), bloomClamp);
         col *= (1.10 - uParams.y * 0.14);

         float vig = 1.0 - smoothstep(0.30, 1.08, length(centered * float2(1.16, 1.04)));

         if(hdrPeak > 0.5)
         {
            float paperWhite = max(1.0, uResolution.z);
            col = HdrFilmicToneMap(col, paperWhite, hdrPeak);
            col *= lerp(0.54, 1.0, vig);
            col *= uParams.z;
            return float4(max(col, 0.0), 1.0);
         }

         col = AcesFilm(col);
         col = pow(max(col, 1e-5), 1.0 / 2.2);
         col *= lerp(0.66, 1.0, vig);
         col *= uParams.z;
         col += InterleavedDither(input.Uv * uResolution.xy) * 0.003;

         return float4(saturate(col), 1.0);
      }
      """;

   public static ReadOnlyMemory<byte> Compile(string source, string entryPoint, string profile, string debugName)
   {
      Result result = Compiler.Compile(
         source,
         entryPoint,
         debugName,
         profile,
         out Blob? bytecode,
         out Blob? errorBlob);

      if(result.Failure || bytecode is null)
      {
         string errorText = errorBlob is not null ? errorBlob.AsString() : result.ToString();
         errorBlob?.Dispose();
         bytecode?.Dispose();
         throw new InvalidOperationException($"HLSL compile failed for {debugName} ({entryPoint}/{profile}): {errorText}");
      }

      using(bytecode)
      using(errorBlob)
      {
         return bytecode.AsBytes().ToArray();
      }
   }

   public static int ValidateAllShaders()
   {
      (string Name, string Source, string Entry, string Profile)[] entries =
      [
         ("FullscreenVS", FullscreenVertexSource, "MainVS", "vs_5_0"),
         ("SkyPS", SkyPixelSource, "MainPS", "ps_5_0"),
         ("BuildingVS", BuildingVertexSource, "MainVS", "vs_5_0"),
         ("BuildingPS", BuildingPixelSource, "MainPS", "ps_5_0"),
         ("FloorVS", FloorVertexSource, "MainVS", "vs_5_0"),
         ("FloorPS", FloorPixelSource, "MainPS", "ps_5_0"),
         ("HighwayVS", HighwayVertexSource, "MainVS", "vs_5_0"),
         ("HighwayPS", HighwayPixelSource, "MainPS", "ps_5_0"),
         ("PacketVS", PacketVertexSource, "MainVS", "vs_5_0"),
         ("PacketPS", PacketPixelSource, "MainPS", "ps_5_0"),
         ("FxVS", FxVertexSource, "MainVS", "vs_5_0"),
         ("FxPS", FxPixelSource, "MainPS", "ps_5_0"),
         ("BrightPassPS", BrightPassPixelSource, "MainPS", "ps_5_0"),
         ("BlurPS", BlurPixelSource, "MainPS", "ps_5_0"),
         ("CompositePS", CompositePixelSource, "MainPS", "ps_5_0"),
      ];

      foreach((string name, string source, string entry, string profile) in entries)
      {
         ReadOnlyMemory<byte> bytes = Compile(source, entry, profile, name);
         if(bytes.Length == 0)
         {
            throw new InvalidOperationException($"Shader {name} compiled to empty bytecode.");
         }
      }

      return entries.Length;
   }
}

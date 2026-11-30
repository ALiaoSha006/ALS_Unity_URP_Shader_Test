Shader "ALiaoSha/ALS_BRP_001"
{
    Properties
    {
        [Header(by ALiaoSha)]
        [Space(22)]

        _Color("基础颜色", Color) = (1,1,1,1)
        _MainTex("主贴图 (RGB)", 2D) = "white" {}
        _AlbedoScale("Albedo强度", Vector) = (1.0, 1.0, 1.0, 1.0)

        [Space(22)]
        _Metallic("金属度", Range(0.0, 1.0)) = 0.5
        _Smoothness("光滑度", Range(0.0, 1.0)) = 0.5

        [Space(22)]
        _BumpMap("法线贴图", 2D) = "bump" {}
        _BumpScale("法线强度", Float) = 1.0

        [Space(22)]
        [Toggle] _EnableOpacity("启用透明度", Float) = 0
        _Opacity("透明度", Range(0.0, 1.0)) = 1.0

        [Space(22)]
        _EmissionColor("自发光颜色", Color) = (0.0, 0.0, 0.0, 1.0)
        _EmissionLevel("自发光强度", Range(0.0, 5.0)) = 0.0

        [Space(22)]
        _Hue("色相", Range(-0.5, 0.5)) = 0.0
        _Saturation("饱和度", Range(-1.0, 1.0)) = 0.0
        _Lightness("明度", Range(-1.0, 1.0)) = 0.0
        _Brightness("亮度", Range(-1.0, 1.0)) = 0.0
        _Contrast("对比度", Range(-1.0, 1.0)) = 0.0

        // ─────────────── 描边设置 ───────────────
        [Space(22)]
        [Toggle] _EnableOutline("启用描边", Float) = 0
        _OutlineColor("描边颜色", Color) = (0, 0, 0, 1)
        _OutlineThickness("描边粗细", Range(0, 0.1)) = 0.02
        _DepthBias("深度偏移", Range(-100, 100)) = 50
    }

    SubShader
    {
        Tags { "RenderType"="Opaque" "Queue"="Geometry" }
        LOD 200

        // ─────────────── 描边 Pass ───────────────
        Pass
        {
            Name "OUTLINE"
            Tags { "LightMode" = "Always" }
            Cull Off
            ZWrite On
            Lighting Off
            Offset [_DepthBias], [_DepthBias]

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
            };

            float _EnableOutline;
            float _OutlineThickness;
            float4 _OutlineColor;

            v2f vert(appdata v)
            {
                if (_EnableOutline <= 0.5) return (v2f)0;
                float3 offset = normalize(v.normal) * _OutlineThickness;
                v.vertex.xyz += offset;
                v2f o;
                o.pos = UnityObjectToClipPos(v.vertex);
                return o;
            }

            fixed4 frag(v2f i) : SV_Target
            {
                return _OutlineColor;
            }
            ENDCG
        }

        // ─────────────── 主材质 Pass ───────────────
        CGPROGRAM
        #pragma surface surf Standard fullforwardshadows alpha:fade
        #pragma target 3.0
        #include "UnityCG.cginc"

        sampler2D _MainTex;
        sampler2D _BumpMap;
        float _BumpScale;
        float _Opacity;
        float _EnableOpacity;

        fixed4 _Color;
        half _Metallic;
        half _Smoothness;
        fixed4 _EmissionColor;
        float _EmissionLevel;
        float4 _AlbedoScale;

        float _Hue, _Saturation, _Lightness, _Brightness, _Contrast;

        struct Input
        {
            float2 uv_MainTex;
        };

        void surf(Input IN, inout SurfaceOutputStandard o)
        {
            fixed4 texColor = tex2D(_MainTex, IN.uv_MainTex);
            fixed3 albedo = lerp(_Color.rgb, _Color.rgb * texColor.rgb, texColor.a);
            albedo *= _AlbedoScale.rgb;

            // 简化颜色调整（替代 HSV）
            float3 adjusted = albedo;

            if (_Hue != 0 || _Saturation != 0 || _Lightness != 0 || _Brightness != 0 || _Contrast != 0)
            {
                // 色相：旋转 RGB 向量（近似）
                float angle = _Hue * 6.283185307; // 弧度
                float cosA = cos(angle), sinA = sin(angle);

                float3 temp = adjusted;
                adjusted.x = cosA * temp.x - sinA * temp.z;
                adjusted.z = sinA * temp.x + cosA * temp.z;

                // 饱和度
                float avg = dot(adjusted, float3(0.299, 0.587, 0.114));
                adjusted = lerp(float3(avg, avg, avg), adjusted, 1.0 + _Saturation);

                // 明度
                adjusted += _Lightness;
                adjusted = saturate(adjusted);

                // 亮度
                adjusted += _Brightness;
                adjusted = saturate(adjusted);

                // 对比度
                adjusted = lerp(0.5, adjusted, _Contrast + 1.0);
            }

            o.Albedo = adjusted;
            o.Metallic = _Metallic;
            o.Smoothness = _Smoothness;

            // 透明度控制
            o.Alpha = _EnableOpacity > 0.5 ? _Opacity * texColor.a : 1.0;

            o.Emission = _EmissionColor.rgb * _EmissionLevel;

            o.Normal = UnpackNormal(tex2D(_BumpMap, IN.uv_MainTex));
            o.Normal *= float3(_BumpScale, _BumpScale, 1.0);
            o.Normal = normalize(o.Normal);
        }
        ENDCG
    }

    FallBack "Diffuse"
}
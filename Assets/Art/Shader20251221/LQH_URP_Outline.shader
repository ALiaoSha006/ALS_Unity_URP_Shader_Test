// ============================================================
// URP 法线外扩描边 Shader
// 原理：顶点沿法线向外偏移，只渲染背面，露出的部分形成轮廓线
// ============================================================
Shader "LQH/LQH_URP_Outline"
{
    Properties
    {
        // --- 描边属性 ---
        _OutlineColor ("描边颜色 / Outline Color", Color) = (0,0,0,1)              // 描边颜色，默认黑色
        _OutlineWidth ("描边粗细 / Outline Width", Range(0.0, 0.1)) = 0.01         // 描边粗细，默认 0.01
        _DepthOffset ("深度偏移 / Depth Offset", Range(-1.0, 1.0)) = 0.0           // 深度偏移，默认 0

        // --- 高级设置 (可选) ---
        // 开启后使用世界空间法线偏移，描边宽度不受模型缩放影响
        [Toggle(_USE_WORLD_SPACE)] _UseWorldSpace("使用世界空间法线 / Use World Space Normals", Float) = 0
        // 剔除模式，默认 Front（只渲染背面，这是描边的常规做法）
        [Enum(UnityEngine.Rendering.CullMode)] _CullMode("剔除模式 / Cull Mode", Float) = 1
    }

    SubShader
    {
        // Shader 的标签，通常用于指定渲染队列和渲染类型
        Tags
        {
            "RenderType"="Transparent"            // 因为涉及透明度混合
            "Queue"="Transparent+100"             // 在透明队列之后渲染，确保描边显示在物体表面之上
            "IgnoreProjector"="True"              // 不被 Projector 影响
            "RenderPipeline" = "UniversalPipeline" // 指定为 URP 管线
            "PreviewType"="Plane"                 // 材质预览使用平面
        }

        // --- 描边 Pass ---
        Pass
        {
            Name "OutlinePass"

            // 设置光照模式为 SRPDefaultUnlit，因为不参与 PBR 光照计算
            Tags { "LightMode" = "SRPDefaultUnlit" }

            // --- 渲染状态 ---
            Cull [_CullMode]                    // 用属性控制剔除模式 (Front=1, Back=2, Off=0)
            ZWrite Off                          // 关闭深度写入，避免描边遮挡后面的物体
            Blend SrcAlpha OneMinusSrcAlpha     // 标准 Alpha 混合
            // Offset [_DepthOffset], [_DepthOffset] // 可选：也可用渲染状态做深度偏移，但顶点着色器中处理更精确

            HLSLPROGRAM
            // 声明需要的 Shader 特性
            #pragma vertex vert
            #pragma fragment frag

            // multi_compile_local 生成两个变体：不使用 / 使用世界空间法线（配合上面的 Toggle 属性）
            #pragma multi_compile_local __ _USE_WORLD_SPACE

            // 包含 URP 核心库（提供各种空间变换函数）
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

            // --- 属性声明 ---
            // 注意：SRP Batcher 要求材质属性放在名为 UnityPerMaterial 的 CBUFFER 中
            CBUFFER_START(UnityPerMaterial)
                float4 _OutlineColor;
                float _OutlineWidth;
                float _DepthOffset;             // 深度偏移属性
            CBUFFER_END

            // --- 主 Pass 的结构体定义 ---

            // --- 顶点着色器输入结构 ---
            struct Attributes_Main
            {
                float4 positionOS   : POSITION;  // 对象空间顶点位置
                float3 normalOS     : NORMAL;    // 对象空间法线
                UNITY_VERTEX_INPUT_INSTANCE_ID   // 实例化支持
            };

            // --- 顶点着色器输出结构 (片元着色器输入) ---
            struct Varyings_Main
            {
                float4 positionHCS  : SV_POSITION; // 裁剪空间顶点位置
                UNITY_VERTEX_INPUT_INSTANCE_ID     // 实例化支持
                UNITY_VERTEX_OUTPUT_STEREO         // VR 立体渲染支持
            };

            // --- 顶点着色器 ---
            Varyings_Main vert(Attributes_Main input)
            {
                Varyings_Main output;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, output);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);

                // 获取顶点在对象空间的位置
                float3 positionOS = input.positionOS.xyz;

                // 根据 Toggle 决定使用对象空间还是世界空间法线
            #if defined(_USE_WORLD_SPACE)
                // 世界空间分支：先把法线和顶点都变换到世界空间，再沿法线偏移
                float3 normalWS = TransformObjectToWorldNormal(input.normalOS);  // 法线转到世界空间
                float3 positionWS = TransformObjectToWorld(positionOS);          // 顶点转到世界空间
                positionWS += normalWS * _OutlineWidth;                          // 沿世界空间法线偏移
                output.positionHCS = TransformWorldToHClip(positionWS);          // 转到裁剪空间
            #else
                // 对象空间分支：直接在模型本地空间沿法线偏移（默认路径）
                float3 normalOS = input.normalOS;
                positionOS += normalOS * _OutlineWidth;
                output.positionHCS = TransformObjectToHClip(positionOS);
            #endif

                // 应用深度偏移
                // 注意：SV_POSITION.z 是裁剪空间深度，w 是齐次坐标分量
                // 这里的偏移是近似的，实际效果可能因相机设置略有不同
                // 如果需要更精确的深度偏移，可以使用 Offset RenderState 或更复杂的计算
                if (_DepthOffset != 0.0)
                {
                    // 把深度偏移应用到 NDC 的 z 值上（多数情况下有效）
                    output.positionHCS.z += _DepthOffset * output.positionHCS.w;
                }

                return output;
            }

            // --- 片元着色器 ---
            half4 frag(Varyings_Main input) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);

                // 直接返回描边颜色，Alpha 通道保留给混合模式使用
                return _OutlineColor;
            }

            ENDHLSL
        }

        // --- 阴影 Pass (可选但推荐) ---
        // 为了让描边也能投射阴影，需要添加 ShadowCaster Pass
        Pass
        {
            Name "ShadowCaster"
            Tags{"LightMode" = "ShadowCaster"}

            ZWrite On ZTest LEqual Cull [_CullMode] // 使用与主 Pass 相同的剔除模式

            HLSLPROGRAM
            #pragma vertex ShadowPassVertex
            #pragma fragment ShadowPassFragment
            #pragma multi_compile_local __ _USE_WORLD_SPACE // 与主 Pass 保持一致，否则阴影和描边会错位
            #pragma multi_compile_instancing                 // GPU 实例化支持
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            // --- 阴影 Pass 的结构体定义 ---

            // --- 阴影 Pass 顶点着色器输入结构 ---
            struct Attributes_Shadow
            {
                float4 positionOS   : POSITION;
                float3 normalOS     : NORMAL;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            // --- 阴影 Pass 顶点着色器输出结构 ---
            struct Varyings_Shadow
            {
                float4 positionCS   : SV_POSITION;
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            // --- 属性声明 (需要在每个 Pass 的 HLSL 块中重新声明) ---
            CBUFFER_START(UnityPerMaterial)
                float _OutlineWidth; // 阴影 Pass 只需要宽度来计算位置
                // 其他属性在这个 Pass 中不需要
            CBUFFER_END

            // --- 阴影 Pass 顶点着色器 ---
            Varyings_Shadow ShadowPassVertex(Attributes_Shadow input)
            {
                Varyings_Shadow output;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, output);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);

                float3 positionOS = input.positionOS.xyz;
            #if defined(_USE_WORLD_SPACE)
                // 世界空间：变换后沿法线偏移（与主 Pass 逻辑一致）
                float3 normalWS = TransformObjectToWorldNormal(input.normalOS);
                float3 positionWS = TransformObjectToWorld(positionOS);
                positionWS += normalWS * _OutlineWidth;
                output.positionCS = TransformWorldToHClip(positionWS);
            #else
                // 对象空间：直接沿法线偏移（与主 Pass 逻辑一致）
                float3 normalOS = input.normalOS;
                positionOS += normalOS * _OutlineWidth;
                output.positionCS = TransformObjectToHClip(positionOS);
            #endif
                return output;
            }

            // --- 阴影 Pass 片元着色器 ---
            half4 ShadowPassFragment(Varyings_Shadow input) : SV_TARGET
            {
                UNITY_SETUP_INSTANCE_ID(input);                    // 设置实例 ID
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);   // 设置 VR 立体视觉索引
                // ShadowCaster Pass 通常只需要输出深度，不需要颜色
                // 返回 0 表示完全不透明的阴影
                return 0;
            }

            ENDHLSL
        }

    }

}

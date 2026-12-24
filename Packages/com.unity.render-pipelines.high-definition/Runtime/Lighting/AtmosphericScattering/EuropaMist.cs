using System;

namespace UnityEngine.Rendering.HighDefinition
{
    [Serializable, VolumeComponentMenu("Sky/Europa Mist")]
    [SupportedOnRenderPipeline(typeof(HDRenderPipelineAsset))]
    public sealed class EuropaMist : VolumeComponent
    {
        public BoolParameter enabled = new BoolParameter(false);
        public MinFloatParameter startDistance = new MinFloatParameter(90f, 0f);
        public MinFloatParameter endDistance = new MinFloatParameter(780f, 0f);
        public ClampedFloatParameter opacity = new ClampedFloatParameter(.19f, 0f, 1f);
        public ClampedFloatParameter aerialDepth = new ClampedFloatParameter(.32f, 0f, 1f);
        public ClampedFloatParameter crystalMist = new ClampedFloatParameter(.115f, 0f, .3f);
        public FloatParameter baseHeight = new FloatParameter(1.5f);
        public MinFloatParameter halfHeight = new MinFloatParameter(3.6f, .01f);
        public MinFloatParameter clearDistance = new MinFloatParameter(1.5f, 0f);
        [Tooltip("Ice drift field: blue = elevation, alpha = snow cover.")]
        public TextureParameter drifts = new TextureParameter(null, TextureDimension.Tex2D);

        static readonly int DistanceParams = Shader.PropertyToID("_EuropaMistDistance");
        static readonly int LayerParams = Shader.PropertyToID("_EuropaMistLayer");
        static readonly int DriftMap = Shader.PropertyToID("_EuropaDrifts");

        internal void Bind(CommandBuffer cmd)
        {
            float start = startDistance.value;
            float inverseRange = 1f / Mathf.Max(.01f, endDistance.value - start);
            cmd.SetGlobalVector(DistanceParams, enabled.value
                ? new Vector4(start, inverseRange, opacity.value, aerialDepth.value) : Vector4.zero);
            cmd.SetGlobalVector(LayerParams, new Vector4(baseHeight.value, 1f / halfHeight.value, crystalMist.value, clearDistance.value));
            cmd.SetGlobalTexture(DriftMap, drifts.value ? drifts.value : Texture2D.grayTexture);
        }
    }
}

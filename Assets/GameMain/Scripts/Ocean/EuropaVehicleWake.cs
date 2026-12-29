using UnityEngine;
using UnityEngine.Rendering;

/// <summary>
/// Recreates the Subnautica Below Zero vehicle water trail from the extracted prefabs:
/// Seatruck twin cone bubble sheets (8x4, 15/s per side, 2-4 s lifetime, 0.5-5 m/s)
/// plus the Seamoth water blob sheet (5x5, 2/s, 4 s lifetime) streaming backwards behind the hull.
/// </summary>
public sealed class EuropaVehicleWake : MonoBehaviour
{
    const string BubbleMaterialPath = "SubnauticaZero/VehicleBubbles/EuropaVehicleBubble";
    const string BlobMaterialPath = "SubnauticaZero/VehicleBubbles/EuropaVehicleWaterBlob";

    [SerializeField] EuropaSeaVehicle vehicle;
    [SerializeField] float wakeScale = 0.5f;
    [SerializeField] float bubbleSizeScale = 1.4f;
    [SerializeField] float bubbleEmission = 15f;
    [SerializeField] float waterBlobEmission = 2f;
    [SerializeField] float minSpeed = 0.1f;
    [SerializeField] float fullSpeed = 2.2f;
    [SerializeField] Vector3 wakeOrigin = new Vector3(0f, 0f, -2.08f);
    [SerializeField] float bubbleSeparation = 0.62f;

    ParticleSystem bubbleUpper;
    ParticleSystem bubbleLower;
    ParticleSystem waterBlob;

    void Awake()
    {
        if (!vehicle)
            vehicle = GetComponentInParent<EuropaSeaVehicle>();
        Build();
    }

    void Build()
    {
        Material bubbleMaterial = Resources.Load<Material>(BubbleMaterialPath);
        Material blobMaterial = Resources.Load<Material>(BlobMaterialPath);
        if (!bubbleMaterial || !blobMaterial)
        {
            Debug.LogWarning("EuropaVehicleWake: vehicle bubble materials are missing under Resources/SubnauticaZero/VehicleBubbles.", this);
            return;
        }

        var root = new GameObject("WaterTrail").transform;
        root.SetParent(transform, false);
        root.localPosition = wakeOrigin;
        // The original xSeamothTrail nodes are rotated 180 degrees so their cones point backwards.
        root.localRotation = Quaternion.Euler(0f, 180f, 0f);
        root.localScale = Vector3.one * wakeScale;

        waterBlob = CreateTrail("WaterTrail_waterBlob", root, Vector3.zero, blobMaterial, false);
        bubbleUpper = CreateTrail("WaterTrail_bubblesUpper", root, Vector3.up * bubbleSeparation, bubbleMaterial, true);
        bubbleLower = CreateTrail("WaterTrail_bubblesLower", root, Vector3.down * bubbleSeparation, bubbleMaterial, true);
    }

    ParticleSystem CreateTrail(string name, Transform parent, Vector3 localPosition, Material material, bool bubbles)
    {
        var go = new GameObject(name);
        go.transform.SetParent(parent, false);
        go.transform.localPosition = localPosition;
        go.transform.localRotation = Quaternion.identity;
        go.transform.localScale = Vector3.one;

        var ps = go.AddComponent<ParticleSystem>();
        ps.Stop(true, ParticleSystemStopBehavior.StopEmittingAndClear);

        var main = ps.main;
        main.loop = true;
        main.playOnAwake = false;
        main.prewarm = false;
        main.duration = 1f;
        main.simulationSpace = ParticleSystemSimulationSpace.Local;
        main.scalingMode = ParticleSystemScalingMode.Shape;
        main.maxParticles = bubbles ? 45 : 8;

        if (bubbles)
        {
            main.startLifetime = new ParticleSystem.MinMaxCurve(2f, 4f);
            main.startSpeed = new ParticleSystem.MinMaxCurve(0.5f, 5f);
            main.startSize = new ParticleSystem.MinMaxCurve(0.05f * bubbleSizeScale, 0.2f * bubbleSizeScale);
            main.gravityModifier = -0.1f;
            main.startColor = new ParticleSystem.MinMaxGradient(
                new Color(0.914f, 0.992f, 1f, 0.196f),
                new Color(0.906f, 0.922f, 1f, 0.85f));
        }
        else
        {
            main.startLifetime = new ParticleSystem.MinMaxCurve(4f);
            main.startSpeed = new ParticleSystem.MinMaxCurve(1f, 2f);
            main.startSize = new ParticleSystem.MinMaxCurve(2.8f, 3.5f);
            main.gravityModifier = 0f;
            main.startColor = new ParticleSystem.MinMaxGradient(
                new Color(0.76f, 0.8f, 0.94f, 0.294f),
                new Color(0.81f, 0.86f, 1f, 0.47f));
        }
        main.startRotation = new ParticleSystem.MinMaxCurve(0f, Mathf.PI * 2f);

        var emission = ps.emission;
        emission.enabled = true;
        emission.rateOverTime = bubbles ? bubbleEmission : waterBlobEmission;

        var shape = ps.shape;
        shape.enabled = true;
        shape.shapeType = ParticleSystemShapeType.Cone;
        shape.angle = bubbles ? 12f : 5f;
        shape.length = 5f;
        shape.radius = bubbles ? 0.23f : 0.5f;
        shape.radiusThickness = 1f;

        var color = ps.colorOverLifetime;
        color.enabled = true;
        var gradient = new Gradient();
        if (bubbles)
        {
            gradient.SetKeys(
                new[] { new GradientColorKey(Color.white, 0f), new GradientColorKey(Color.white, 1f) },
                new[] { new GradientAlphaKey(1f, 0f), new GradientAlphaKey(0f, 1f) });
        }
        else
        {
            gradient.SetKeys(
                new[] { new GradientColorKey(Color.white, 0f), new GradientColorKey(Color.white, 1f) },
                new[] { new GradientAlphaKey(0f, 0f), new GradientAlphaKey(0.235f, 0.0706f), new GradientAlphaKey(0f, 1f) });
        }
        color.color = new ParticleSystem.MinMaxGradient(gradient);

        var size = ps.sizeOverLifetime;
        size.enabled = true;
        size.separateAxes = false;
        size.size = new ParticleSystem.MinMaxCurve(1f, bubbles
            ? AnimationCurve.Linear(0f, 1f, 1f, 0f)
            : AnimationCurve.Linear(0f, 0.7f, 1f, 1f));

        var rotation = ps.rotationOverLifetime;
        rotation.enabled = true;
        rotation.separateAxes = false;
        rotation.z = new ParticleSystem.MinMaxCurve(bubbles ? -1.396f : -0.1745f, bubbles ? 1.396f : 0.1745f);

        var sheet = ps.textureSheetAnimation;
        sheet.enabled = true;
        sheet.animation = ParticleSystemAnimationType.WholeSheet;
        sheet.numTilesX = bubbles ? 8 : 5;
        sheet.numTilesY = bubbles ? 4 : 5;
        sheet.cycleCount = bubbles ? 2 : 4;
        sheet.rowMode = ParticleSystemAnimationRowMode.Random;
        sheet.fps = 30f;
        sheet.frameOverTime = new ParticleSystem.MinMaxCurve(1f, AnimationCurve.Linear(0f, 0f, 1f, 1f));

        var renderer = go.GetComponent<ParticleSystemRenderer>();
        renderer.sharedMaterial = material;
        renderer.renderMode = ParticleSystemRenderMode.Billboard;
        renderer.alignment = ParticleSystemRenderSpace.View;
        renderer.lengthScale = 2f;
        renderer.velocityScale = 0f;
        renderer.sortMode = ParticleSystemSortMode.None;
        renderer.shadowCastingMode = ShadowCastingMode.Off;
        renderer.receiveShadows = false;
        return ps;
    }

    void LateUpdate()
    {
        float water = Shader.GetGlobalFloat("_OceanWaterLevel");
        float speed = vehicle ? Mathf.Abs(vehicle.ForwardSpeed) : 0f;
        bool underwater = vehicle ? vehicle.IsUnderwater : transform.position.y < water - 0.2f;
        float emit = underwater
            ? Mathf.Clamp01((speed - minSpeed) / Mathf.Max(fullSpeed - minSpeed, 0.01f))
            : 0f;

        Drive(bubbleUpper, bubbleEmission, emit);
        Drive(bubbleLower, bubbleEmission, emit);
        Drive(waterBlob, waterBlobEmission, emit);
    }

    static void Drive(ParticleSystem ps, float baseRate, float emit)
    {
        if (!ps)
            return;
        bool want = emit > 0.001f;
        var emission = ps.emission;
        emission.enabled = want;
        emission.rateOverTime = baseRate * Mathf.Max(emit, 0.001f);
        if (want)
        {
            if (!ps.isPlaying)
                ps.Play();
        }
        else if (ps.isPlaying)
        {
            ps.Stop(true, ParticleSystemStopBehavior.StopEmitting);
        }
    }
}

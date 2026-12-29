using UnityEngine;

/// <summary>Geology in metres relative to sea level. XZ is the horizontal plane.</summary>
internal static class EuropaSeabedRelief
{
    static float Noise(float x, float z) => 2f * Mathf.PerlinNoise(x + 793.37f, z + 1169.21f) - 1f;

    static float Ramp(float x, float start, float end)
    {
        float t = Mathf.Clamp01((x - start) / (end - start));
        return t * t * (3f - 2f * t);
    }

    // A resistant layer alternating with a softer band. Retain a small slope on
    // every tread so the strata weather into tilted shelves, not flat stair steps.
    static float Bedding(float y)
    {
        float phase = y - Mathf.Floor(y);
        return Ramp(phase, 0.27f, 0.73f) - phase;
    }

    static float Spur(float x, float z, float rx, float rz)
    {
        x /= rx;
        z /= rz;
        float r2 = x * x + z * z;
        return 1f - Ramp(r2, 0.035f, 1f);
    }

    internal static float Height(float x, float z)
    {
        // Faults and smaller fractures displace all contacts together, including
        // the edges of the hand-shaped near-field landforms.
        float fold = Noise(0.017f * x, 0.017f * z);
        float joint = Noise(0.118f * x + 21f, 0.118f * z);
        float u = x + 11f * fold + 3.8f * Noise(0.057f * x, 0.057f * z) + 1.4f * joint;
        float v = z + 10f * Noise(0.021f * z, 0.021f * x + 18f) + 3f * Noise(0.081f * z, 0.081f * x);
        float distance = Mathf.Sqrt(u * u + v * v * 0.64f);
        float outer = Ramp(distance, 94f, 165f);
        float rise = 0f;
        if (outer < 1f)
        {
            // The low thalweg is open all the way from the descent to the arch;
            // after the crossing it bends west into a second, deeper cut.
            float channel = Mathf.Abs(Mathf.Lerp(x, u, 0.4f + 0.6f * Ramp(Mathf.Abs(x), 6f, 28f))
                + 9f * Ramp(z, 34f, 91f) + 2.4f * Mathf.Sin(0.047f * z));
            rise = 7f * Ramp(channel, 10f, 18f) + 9.5f * Ramp(channel, 22f, 29f)
                + 6f * Ramp(channel, 37f, 47f) + 25f * Ramp(channel, 57f, 66f)
                + (16f + 12f * fold) * Ramp(channel, 74f, 88f);
            rise -= 7f * Ramp(v, 52f, 96f) * (1f - Ramp(channel, 11f, 42f));
            // Dipping dikes: low eroded toes at the landing, tall broken fins
            // along the rim, and a split ridge beyond the first span.
            rise += 10f * Spur(u + 24f + 0.20f * v, v + 17f, 8f, 23f);
            rise += 16f * Spur(u - 29f - 0.28f * v, v + 2f, 9f, 21f);
            rise += 31f * Spur(u + 71f - 0.17f * v, v - 15f, 13f, 36f);
            rise += 41f * Spur(u - 76f - 0.21f * v, v + 25f, 10f, 31f);
            rise += 28f * Spur(u - 16f - 0.11f * v, v - 66f, 13f, 25f);
            rise += 20f * Spur(u + 15f + 0.19f * v, v - 78f, 9f, 24f);
            rise += 26f * Ramp(-v, 54f, 84f) * Ramp(u - 0.4f * v, 4f, 38f);
        }
        if (outer > 0f)
        {
            // The outer slopes are crossed by a second, oblique fault system:
            // sunken channels, tablelands and isolated volcanic wall remnants.
            float fault = Mathf.Abs(Noise(0.0061f * u + 38f, 0.0075f * v));
            float block = Noise(0.011f * u + 0.003f * v, 0.012f * v - 12f);
            float plateau = 14f + 38f * Noise(0.0035f * u, 0.0035f * v)
                + 17f * block + 18f * Ramp(fault, 0.08f, 0.24f)
                + 28f * Ramp(block, 0.19f, 0.47f) - 17f * (1f - Ramp(fault, 0f, 0.09f));
            rise = Mathf.Lerp(rise, plateau, outer);
        }
        float beds = 0.021f * u - 0.014f * v + 0.35f * fold;
        rise += 3.7f * Bedding(rise * 0.19f + beds) * Ramp(Mathf.Abs(rise), 1f, 12f);
        float talus = 1.35f * Noise(0.069f * x, 0.069f * z + 75f) + 0.72f * joint
            + 0.31f * Noise(0.27f * x - 0.06f * z, 0.27f * z);
        return -426f + rise + 3.1f * fold + talus;
    }

    // Start and end are the two mouths. Width is the half-width of the aperture,
    // not of the external mass. Bow bends the gallery laterally between its ends.
    internal static readonly Passage[] Passages =
    {
        new Passage(   0,   13,    0,   24, 17, 34,  0),
        new Passage( -43,   -6,  -53,   64,  9, 17, -4),
        new Passage(  50,   22,   66,  107, 11, 22,  6),
        new Passage( -13,  104,   -6,  117, 14, 26,  1),
        new Passage( -66,  -66, -110, -108, 13, 24, -8),
        new Passage(  34,  -87,   57,  -97, 12, 21,  2),
        new Passage(-161,   33, -211,   72, 14, 27,  8),
        new Passage( 139,  -48,  166,  -62, 16, 27,  3),
        new Passage(  58,  193,  112,  211, 12, 23, -7),
        new Passage( -65,  269,  -73,  285, 18, 29, -2),
        new Passage( 217, -278,  172, -334, 14, 26, 11),
        new Passage(-323, -203, -349, -210, 17, 33, -3),
        new Passage( 351,  144,  374,   84, 15, 23,  8),
        new Passage(-417,  318, -369,  371, 17, 28, 10),
        new Passage( 214,  511,  192,  543, 19, 35, -5),
        new Passage( 502, -410,  565, -432, 13, 22, -6)
    };

    internal static readonly Passage ShelfBridge = new(5, 15, 6, 22, 7, 11, 0, shelf: true);

    internal readonly struct Passage
    {
        // Corresponding (x,y) knots on the soffit and the crown. The large
        // buttresses are undercut below a hard bed, with a fractured east lip.
        static readonly Vector4[] Section =
        {
            new Vector4(-1.35f, -0.48f, -2.19f, -0.48f),
            new Vector4(-1.15f,  0.03f, -2.01f,  0.04f),
            new Vector4(-0.93f,  0.26f, -1.71f,  0.31f),
            new Vector4(-1.00f,  0.49f, -1.76f,  0.64f),
            new Vector4(-0.90f,  0.65f, -1.56f,  0.95f),
            new Vector4(-0.76f,  0.81f, -1.44f,  1.22f),
            new Vector4(-0.56f,  0.86f, -1.07f,  1.35f),
            new Vector4(-0.32f,  0.96f, -0.66f,  1.31f),
            new Vector4(-0.02f,  1.00f, -0.06f,  1.32f),
            new Vector4( 0.31f,  0.94f,  0.46f,  1.25f),
            new Vector4( 0.59f,  0.90f,  0.90f,  1.29f),
            new Vector4( 0.73f,  0.76f,  1.30f,  1.17f),
            new Vector4( 0.91f,  0.71f,  1.60f,  1.12f),
            new Vector4( 1.04f,  0.51f,  1.61f,  0.78f),
            new Vector4( 0.96f,  0.29f,  1.84f,  0.45f),
            new Vector4( 1.21f,  0.04f,  1.92f,  0.06f),
            new Vector4( 1.43f, -0.48f,  2.30f, -0.48f)
        };

        readonly Vector2 start, forward, right;
        readonly float length, width, height, bow;
        readonly bool shelf;
        readonly int steps, bevel, subdivisions;
        internal int Across => subdivisions * (Section.Length - 1);
        internal int Around => 2 * (steps + bevel);

        internal Passage(float x, float z, float endX, float endZ, float width, float height, float bow, bool shelf = false)
        {
            this.shelf = shelf;
            start = new Vector2(x, z);
            Vector2 axis = new Vector2(endX - x, endZ - z);
            length = axis.magnitude;
            forward = axis / length;
            right = new Vector2(forward.y, -forward.x);
            this.width = width;
            this.height = height;
            this.bow = bow;
            bool near = start.sqrMagnitude < 135f * 135f;
            subdivisions = near ? 7 : 4;
            steps = length < 40f ? (near ? 20 : 16) : (near ? 72 : 38);
            bevel = near ? 12 : 8;
        }

        // Sweep the section out along the crest and back through the vault. At
        // each end turn through the rock thickness on an irregular rounded rim;
        // there are no cut planes, portal caps or independent pieces to align.
        internal void Sculpt(Vector3[] points, Color32[] visibility, float level)
        {
            int columns = Across + 1;
            System.Span<Vector4> profiles = stackalloc Vector4[columns];
            System.Span<float> ribs = stackalloc float[columns];
            for (int col = 0; col < columns; col++)
            {
                int knot = Mathf.Min(col / subdivisions, Section.Length - 2);
                float blend = (col - knot * subdivisions) / (float)subdivisions;
                profiles[col] = Vector4.Lerp(Section[knot], Section[knot + 1], blend);
                ribs[col] = Noise(col * (0.48f / subdivisions), start.x + 0.1f * start.y);
            }

            for (int row = 0; row < Around; row++)
            {
                bool returning = row >= steps + bevel;
                int segment = returning ? row - steps - bevel : row;
                float t = Mathf.Min(segment, steps) / (float)steps;
                float turn = Mathf.PI * Mathf.Max(0, segment - steps) / bevel;
                float shell = 0.5f + 0.5f * Mathf.Cos(turn);
                float advance = width * 0.36f * Mathf.Sin(turn);
                if (returning)
                {
                    t = 1f - t;
                    shell = 1f - shell;
                    advance = -advance;
                }
                float chamber = 4f * t * (1f - t);
                Vector2 center = start + forward * (length * t + advance) + right * (bow * chamber);
                float swell = Noise(center.x * 0.051f, center.y * 0.051f);
                float span = width * (1f + 0.19f * swell + 0.11f * chamber);
                float clearance = height * (1f + 0.13f * swell + 0.07f * chamber);
                float bed = shelf ? EuropaShelf.Top(center.x, center.y) : Height(center.x, center.y);
                float erosion = shelf ? .33f : 1;
                float daylight = 1f - Ramp(Mathf.Min(t, 1f - t) * length, 0f, width * 1.75f);
                float inner = 0.19f + 0.43f * daylight;
                float ambient = Mathf.Lerp(inner, 1f, shell);
                for (int col = 0; col < columns; col++)
                {
                    Vector4 pair = profiles[col];
                    float lateral = Mathf.Lerp(pair.x, pair.z, shell);
                    float vertical = Mathf.Lerp(pair.y, pair.w, shell);
                    // Separate the two lips in depth with deep scallops. Offset
                    // the same rock rib coherently across the whole cross section.
                    float rib = ribs[col];
                    float skew = 0.16f * (vertical - 0.55f) + 0.28f * rib;
                    Vector2 p = center + right * (lateral * span) + forward * (width * skew);
                    float y = bed + vertical * clearance;
                    float fault = Noise(0.092f * p.x, 0.092f * p.y);
                    float seam = 0.22f * y + 0.029f * p.x + 0.012f * p.y + 0.23f * fault;
                    // Break the silhouette into fluted basalt and thin, recessed
                    // bedding planes; displacement is continuous around each rim.
                    float recess = Bedding(seam);
                    float flute = Noise(0.23f * p.x + 0.034f * y, 0.23f * p.y);
                    float grain = Noise(0.41f * p.x + 0.21f * p.y, 0.32f * y);
                    p += right * (erosion * (1.35f * fault + 0.75f * flute + 0.37f * grain + 1.7f * recess));
                    p += forward * (erosion * (0.83f * Noise(0.18f * y, 0.19f * p.x - 0.16f * p.y) + 0.48f * grain));
                    y += erosion * (1.9f * fault + 0.44f * grain + 2.9f * recess) + 0.07f * height * rib;
                    if (col == 0 || col == Across) y = shelf ? -52f : -550f;
                    int i = row * columns + col;
                    points[i] = new Vector3(p.x, level + y, p.y);
                    byte turf = shelf ? (byte)(255f * EuropaShelf.Turf(p.x, p.y)) : (byte)0;
                    visibility[i] = new Color32((byte)(255f * ambient), turf, 0, 255);
                }
            }
        }
    }
}

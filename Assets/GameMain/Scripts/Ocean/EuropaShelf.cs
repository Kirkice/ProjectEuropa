using UnityEngine;

// A folded surface, not a height offset on the abyssal bed: the pilot can
// follow the wall down and pass under the shelf to the original vent field.
public static class EuropaShelf
{
    internal const int Cells = 72;
    internal const int Width = 6 * Cells, Length = 5 * Cells;

    static float Noise(float x, float z) => 2f * Mathf.PerlinNoise(185.3f + x, 324.7f + z) - 1f;
    static float Ramp(float a, float b, float t) => Mathf.SmoothStep(0, 1, (t - a) / (b - a));

    // A shared erosion field drives the pigment and where sessile life can root.
    public static float Turf(float x, float z)
    {
        float cover = Noise(x * .062f, z * .083f) + .43f * Noise(x * .17f, z * .23f) + .09f;
        float current = Mathf.Abs(x - 1 - 5 * Mathf.Sin(z * .073f) + 1.9f * Noise(x * .09f, z * .091f));
        return Ramp(-.26f, .29f, cover) * Ramp(1.1f, 4.2f, current);
    }

    static float Bench(float x, float z, float rx, float rz)
    {
        x /= rx;
        z /= rz;
        float r = x * x + z * z;
        return .72f * (1 - Ramp(.46f, .94f, r)) + .28f * (1 - Ramp(.86f, 1.45f, r));
    }

    internal static float Top(float x, float z)
    {
        float fold = Noise(x * .036f, z * .036f);
        float chip = Noise(x * .29f, z * .29f);
        float u = x + 2.9f * fold + .52f * chip;
        float v = z + 3.4f * Noise(z * .032f, x * .046f) + .85f * Noise(z * .15f, x * .15f);
        // Two low shelves meet obliquely. Their fronts are offset along the
        // current; the lower sandy saddle opens into a much deeper eastern basin.
        float west = Bench(u + 16 + .43f * v, v + 3, 12, 19);
        float east = Bench(u - 19 + .32f * v, v - 6, 11, 13);
        float bank = 6.7f * west + 5.6f * east + 4.6f * Bench(u + 12, v - 27, 13, 10)
                   + 3.3f * Bench(u + 34 - .26f * v, v + 21, 10, 15);
        float basin = Ramp(14, 42, u + .24f * v);
        float cut = Mathf.Abs(u - 1 - 5 * Mathf.Sin(v * .073f));
        float channel = 1 - Ramp(3.8f, 10, cut);
        float depth = 14 + 15 * basin + 7 * Ramp(10, 41, v) + (3 + 6 * Ramp(-6, 18, v)) * channel;
        float outer = Ramp(32, 88, Mathf.Sqrt(u * u + .64f * v * v));
        float beds = Noise(.024f * u, .018f * v + 9) + .38f * Noise(.071f * u, .045f * v);
        float y = bank - depth + outer * (13 * beds + 6 * Ramp(.03f, .27f, beds) - 7);
        y += 2.2f * fold + .58f * Noise(.12f * x, .13f * z);
        float stratum = Mathf.Repeat(.44f * y + .045f * u - .016f * v, 1);
        y += (1 - .78f * channel) * (1.28f * (Ramp(.2f, .78f, stratum) - stratum) + .28f * chip);
        return Mathf.Min(-5.6f, y);
    }

    // Half-metre sampling around the landing. Extend the outer skirts into the
    // deep floor, with the lower lip retreating north to leave the dive line open.
    internal static Vector3 Point(int col, int row)
    {
        float i = col - Width / 2;
        float spread = Mathf.Max(0, Mathf.Abs(i) - 100);
        float x = .5f * i + Mathf.Sign(i) * .012f * spread * spread;
        float sides = Ramp(4, 40, Mathf.Abs(x));
        float lip = -19 + 1.4f * Noise(x * .071f, 0) - sides *
            (20 + 7 * Noise(.03f * x, 15) + 5 * Mathf.Sin(x * .09f));
        float t = (row - Cells) * .5f;
        float far = Mathf.Max(0, t - 58);
        // Relax the scalloped contour into a regular grid inland. Continuing
        // the front's skew across the plateau produces thin sliver triangles.
        float z = Mathf.Lerp(lip, -19, Ramp(0, 32, t)) + t + .022f * far * far;
        float y;
        if (t >= 0)
        {
            y = Top(x, z) - 4.3f * (1 - Ramp(0, 4, t));
        }
        else
        {
            float f = -t / (Cells * .5f);
            float fall = f * (43 + 520 * f * f);
            float rock = Noise(.043f * x, .023f * fall);
            float weather = Noise(.17f * x + .04f * fall, .21f * fall);
            float seam = Mathf.Repeat(.18f * fall + .06f * x + .34f * rock, 1);
            float ledge = 2.6f * (Ramp(.16f, .75f, seam) - seam);
            z = lip + (102 + 16 * rock) * Ramp(0, 375, fall)
                + Ramp(0, 5, fall) * (2.8f * rock + .93f * weather + ledge)
                - Ramp(0, 4, fall) * (1 - Ramp(4, 17, fall)) * (1 + 1.6f * sides);
            y = Top(x, lip) - 4.3f - fall;
        }
        y -= 550 * Ramp(165, 268, Mathf.Abs(x) + 8 * Noise(.025f * x, .018f * z));
        y -= 550 * Ramp(181, 291, t + .022f * far * far + 12 * Noise(.031f * x, .017f * z));
        return new Vector3(x, y, z);
    }
}

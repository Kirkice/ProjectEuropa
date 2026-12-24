using UnityEngine;
using static CabinMesh;

internal static class EuropaAft
{
    static readonly Color Petrol = new(.028f, .155f, .173f);
    static readonly Color Canvas = new(.32f, .25f, .162f);
    static readonly Color Ochre = new(.59f, .31f, .052f);
    static readonly Color Tile = new(.21f, .26f, .28f);
    static readonly Color Warm = new(1f, .72f, .41f, 0f);
    static readonly Color Ice = new(.19f, .59f, .68f);

    public static void Build(CabinMesh m)
    {
        // Continuous pressure skin behind the separate deck plates and wall liners.
        m.Box(new(0, .93f, -6.375f), new(2.12f, .1f, 12.55f), Rubber);
        m.Box(new(0, 2.92f, -6.375f), new(2.12f, .1f, 12.55f), Graphite);
        for (int s = -1; s <= 1; s += 2)
            m.Box(new(s * 1.075f, 1.925f, -6.375f), new(.07f, 1.89f, 12.55f), Graphite);

        Bay(m, -.1f, -3.6f, 4, Steel, Cyan);
        Bay(m, -3.6f, -8.4f, 6, Petrol, Warm);
        Bay(m, -8.4f, -12.65f, 5, Ochre, Amber);
        Collar(m, -3.6f, Petrol, Cyan, "02 / LAB");
        Collar(m, -8.4f, Ochre, Amber, "03 / CARGO");
        SuitLockers(m);
        Bench(m);
        Scanner(m);
        Freight(m);
        Hatch(m);
    }

    static void Bay(CabinMesh m, float start, float end, int count, Color stripe, Color light)
    {
        float span = start - end, step = span / count, mid = (start + end) * .5f;
        for (int i = 0; i < count; i++)
        {
            float z = start - step * (i + .5f);
            m.Box(new(0, .984f, z), new(2.09f, .032f, step - .012f), Tile);
            m.Box(new(0, 2.866f, z), new(1.57f, .032f, step - .015f), Steel);
            for (int s = -1; s <= 1; s += 2)
            {
                m.Box(new(s * 1.035f, 1.925f, z), new(.03f, 1.86f, step - .014f), Hull);
                m.Box(new(s * .425f, 1.001f, z), new(.026f, .002f, step - .066f), stripe);
                m.Box(new(s * .365f, 1.002f, z + step * .36f), new(.056f, .004f, .025f), Hull);
                m.Box(new(s * .54f, 2.821f, z), new(.075f, .012f, step - .14f), light);
            }
        }
        for (int s = -1; s <= 1; s += 2)
        {
            m.Box(new(s * .54f, 2.841f, mid), new(.142f, .04f, span), Graphite);
            m.Box(new(s * .9f, 2.762f, mid), new(.29f, .19f, span), Graphite);
            m.Box(new(s * .825f, 2.672f, mid), new(.135f, .028f, span), stripe);
            m.Box(new(s * .992f, 1.106f, mid), new(.074f, .214f, span), Graphite);
            m.Box(new(s * .949f, 1.144f, mid), new(.016f, .025f, span), light);
        }
        m.Box(new(0, 2.837f, mid), new(.22f, .035f, span), Graphite);
        m.Box(new(0, 2.817f, mid), new(.148f, .012f, span), Tile);
    }

    static void Collar(CabinMesh m, float z, Color enamel, Color light, string legend)
    {
        m.Box(new(0, 1.004f, z), new(1.92f, .008f, .58f), Graphite);
        for (int j = -2; j <= 2; j++)
        {
            float d = z + j * .129f;
            Color c = Mathf.Abs(j) == 2 ? Steel : Rubber;
            float x = j == 0 ? .765f : .812f;
            m.Box(new(0, 2.771f, d), new(1.92f, .202f, .118f), c);
            m.Box(new(0, 1.01f, d), new(1.5f, .008f, .055f), Tile);
            for (int s = -1; s <= 1; s += 2)
            {
                m.Box(new(s * x, 1.85f, d), new(.425f, 1.7f, .12f), c);
                m.Bar(new(s * .664f, 2.407f, d), new(s * .367f, 2.716f, d), .113f, c);
            }
        }
        for (int s = -1; s <= 1; s += 2)
        {
            m.Box(new(s * .543f, 1.837f, z), new(.027f, 1.59f, .125f), enamel);
            m.Box(new(s * .525f, 1.961f, z), new(.016f, .937f, .036f), light);
            for (int face = -1; face <= 1; face += 2)
            {
                float d = z + face * .33f;
                m.Box(new(s * .73f, 1.863f, d), new(.24f, 1.714f, .072f), enamel);
                m.Box(new(s * .658f, 2.198f, d + face * .038f), new(.038f, .54f, .012f), light);
                m.Box(new(s * .71f, 1.315f, d + face * .04f), new(.198f, .238f, .017f), Graphite);
                for (int k = -1; k <= 1; k++)
                    m.Box(new(s * .71f, 1.315f + k * .063f, d + face * .051f), new(.146f, .022f, .01f), Ochre, roll: s * 14);
            }
        }
        m.Box(new(0, 2.719f, z + .335f), new(1.33f, .208f, .082f), Graphite);
        m.Text(legend, new(0, 2.712f, z + .38f), .107f, White, yaw: 180);
    }

    static void SuitLockers(CabinMesh m)
    {
        m.Box(new(-.891f, 1.885f, -1.75f), new(.29f, 1.677f, 2.65f), Graphite);
        for (int i = 0; i < 4; i++)
        {
            float z = -.775f - i * .65f;
            m.Box(new(-.719f, 1.898f, z), new(.078f, 1.52f, .621f), i == 2 ? Orange : Hull);
            m.Box(new(-.671f, 2.28f, z), new(.025f, .247f, .597f), Steel);
            m.Box(new(-.65f, 2.28f, z), new(.022f, .112f, .274f), Graphite);
            m.Box(new(-.634f, 2.28f, z + .073f), new(.015f, .04f, .073f), Cyan);
            m.Box(new(-.645f, 1.87f, z + .213f), new(.09f, .212f, .052f), Graphite);
            for (int k = 0; k < 4; k++)
                m.Box(new(-.677f, 1.298f + k * .045f, z), new(.014f, .017f, .346f), Rubber);
        }
        // Paired oxygen manifolds with bent feed lines and retaining bands.
        m.Box(new(.97f, 1.91f, -1.75f), new(.136f, 1.585f, 2.7f), Petrol);
        for (int i = 0; i < 4; i++)
        {
            float z = -.805f - i * .625f;
            m.Box(new(.771f, 1.782f, z), new(.306f, 1.103f, .403f), Hull);
            m.Box(new(.771f, 2.346f, z), new(.235f, .087f, .286f), Ice);
            m.Box(new(.771f, 2.44f, z), new(.098f, .108f, .098f), Steel);
            m.Box(new(.771f, 2.5f, z), new(.161f, .036f, .162f), Orange);
            m.Bar(new(.779f, 2.43f, z), new(.921f, 2.567f, z), .04f, Rubber);
            for (int j = -1; j <= 1; j += 2)
                m.Box(new(.771f, 1.782f + j * .347f, z), new(.341f, .072f, .436f), Graphite);
        }
        m.Box(new(.591f, 1.787f, -1.75f), new(.052f, .18f, 2.68f), Steel);
        m.Text("O2", new(.56f, 1.787f, -1.75f), .112f, Hull, yaw: 90);
    }

    static void Bench(CabinMesh m)
    {
        m.Box(new(.959f, 2.196f, -5.99f), new(.145f, .977f, 3.89f), Petrol);
        m.Box(new(.83f, 1.43f, -5.99f), new(.394f, .754f, 3.86f), Graphite);
        for (int i = 0; i < 5; i++)
        {
            float z = -4.478f - i * .756f;
            for (int k = 0; k < 3; k++)
            {
                float y = 1.215f + .229f * k;
                m.Box(new(.615f, y, z), new(.061f, .208f, .733f), Hull);
                m.Box(new(.573f, y + .044f, z), new(.033f, .039f, .325f), Steel);
            }
            m.Box(new(.765f, 2.626f, z), new(.31f, .251f, .732f), Hull);
            m.Box(new(.728f, 2.493f, z), new(.112f, .021f, .684f), Warm);
        }
        m.Box(new(.773f, 1.823f, -5.99f), new(.514f, .081f, 3.916f), Steel);
        m.Box(new(.773f, 1.876f, -5.99f), new(.52f, .026f, 3.932f), Hull);
        m.Box(new(.512f, 1.825f, -5.99f), new(.012f, .025f, 3.7f), Amber);
        // Two refrigerated sample cassettes, each with a suspended row of ice cores.
        for (int row = 0; row < 2; row++)
        {
            float center = -4.717f - row * 1.224f;
            m.Box(new(.858f, 2.196f, center), new(.092f, .552f, 1.166f), Rubber);
            for (int s = -1; s <= 1; s += 2)
                m.Box(new(.761f, 2.19f + s * .206f, center), new(.196f, .054f, 1.158f), Steel);
            for (int i = 0; i < 6; i++)
            {
                float z = center - .46f + .184f * i;
                float h = .1f + .039f * ((i * 3 + row) % 5);
                m.Box(new(.746f, 2.186f, z), new(.095f, .364f, .108f), Ice);
                m.Box(new(.693f, 2.013f + h * .5f, z), new(.014f, h, .078f), i == 4 ? Amber : Cyan);
                m.Box(new(.739f, 2.341f, z), new(.128f, .06f, .128f), row == 0 ? Orange : Hull);
                m.Box(new(.69f, 2.088f, z), new(.037f, .045f, .11f), Hull);
            }
        }
        // Analysis stage, twin objectives and articulated eyepiece.
        m.Box(new(.714f, 1.922f, -6.943f), new(.313f, .066f, .49f), Graphite);
        m.Box(new(.712f, 1.966f, -6.9f), new(.212f, .025f, .233f), Cyan);
        m.Bar(new(.756f, 1.955f, -7.105f), new(.756f, 2.26f, -7.17f), .09f, Steel);
        m.Box(new(.742f, 2.249f, -7.022f), new(.174f, .137f, .368f), Hull);
        for (int s = -1; s <= 1; s += 2)
        {
            m.Box(new(.736f + .042f * s, 2.126f, -6.909f), new(.062f, .123f, .076f), Graphite);
            m.Bar(new(.698f, 2.286f, -6.981f + s * .047f), new(.563f, 2.409f, -6.981f + s * .047f), .064f, Rubber);
        }
        for (int i = 0; i < 3; i++)
            m.Box(new(.707f, 1.904f + i * .03f, -7.574f), new(.262f, .03f, .341f), i == 1 ? Orange : Canvas, yaw: 7 - i * 5);
    }

    static void Scanner(CabinMesh m)
    {
        m.Box(new(-.858f, 1.91f, -6), new(.346f, 1.62f, 3.864f), Steel);
        for (int i = -1; i <= 1; i += 2)
        {
            float z = -6 + i * 1.512f;
            m.Box(new(-.649f, 1.92f, z), new(.123f, 1.459f, .742f), Hull);
            m.Box(new(-.576f, 2.266f, z), new(.027f, .434f, .526f), Petrol);
            m.Box(new(-.553f, 2.266f, z), new(.024f, .089f, .31f), White);
            m.Box(new(-.553f, 2.266f, z), new(.025f, .302f, .09f), White);
            m.Box(new(-.56f, 1.836f, z), new(.08f, .065f, .382f), Steel);
        }
        m.Box(new(-.661f, 2.23f, -6), new(.106f, .804f, 2.122f), Graphite);
        m.Box(new(-.601f, 2.228f, -6), new(.025f, .679f, 1.971f), Rubber);
        m.Text("CORE / 07", new(-.582f, 2.449f, -6.61f), .062f, Cyan, yaw: -90);
        for (int i = 0; i < 5; i++)
        {
            float width = .231f + i % 3 * .098f;
            m.Box(new(-.584f, 2.31f - .064f * i, -6.836f + width * .5f), new(.014f, .023f, width), i == 3 ? Amber : Steel);
        }
        // Depth profile over a fine survey grid.
        for (int i = 0; i < 6; i++)
            m.Box(new(-.585f, 2.218f, -6.218f + .216f * i), new(.011f, .493f, .007f), Petrol);
        for (int i = 0; i < 24; i++)
        {
            float h = .216f + .086f * Mathf.Sin(i * .42f) + .054f * Mathf.Cos(i * 1.23f);
            float z = -6.196f + .045f * i;
            m.Box(new(-.574f, 1.986f + h * .5f, z), new(.012f, h, .031f), Ice);
            m.Box(new(-.574f, 2.006f + h, z), new(.012f, .023f, .031f), Cyan);
        }
        m.Box(new(-.608f, 1.774f, -6), new(.22f, .114f, 2.13f), Graphite);
        for (int i = 0; i < 3; i++)
        {
            float z = -6.7f + .7f * i;
            m.Box(new(-.642f, 1.423f, z), new(.109f, .523f, .664f), Petrol);
            for (int j = 0; j < 5; j++)
            {
                m.Box(new(-.581f, 1.306f + j * .055f, z), new(.022f, .026f, .479f), Rubber);
                m.Box(new(-.546f, 1.837f, z - .182f + .091f * j), new(.06f, .022f, .061f), j == 3 ? Amber : Steel);
            }
        }
    }

    static void Freight(CabinMesh m)
    {
        for (int s = -1; s <= 1; s += 2)
        {
            for (int level = 0; level < 4; level++)
            {
                float y = 1.083f + .525f * level;
                m.Box(new(s * .785f, y, -10.624f), new(.481f, .071f, 3.54f), Graphite);
                m.Box(new(s * .538f, y, -10.624f), new(.024f, .036f, 3.552f), Ochre);
            }
            for (int bay = 0; bay <= 4; bay++)
            {
                float z = -8.883f - bay * .87f;
                m.Box(new(s * .536f, 1.86f, z), new(.072f, 1.72f, .074f), Steel);
                m.Box(new(s * .527f, 2.526f, z), new(.085f, .163f, .083f), Orange);
                if (bay == 4) break;
                for (int level = 0; level < 3; level++)
                {
                    float y = 1.12f + .525f * level;
                    int kind = (bay + level * 2 + s + 1) % 5;
                    if (kind == 4)
                    {
                        // Low strapped soft packs leave a visible gap above them.
                        for (int j = -1; j <= 1; j += 2)
                        {
                            float d = z - .435f + j * .194f;
                            m.Box(new(s * .79f, y + .137f, d), new(.389f, .274f, .368f), Canvas);
                            m.Box(new(s * .79f, y + .137f, d), new(.403f, .291f, .061f), Rubber);
                        }
                        continue;
                    }
                    Crate(m, s, y, z - .435f, kind == 0 ? Orange : kind == 1 ? Petrol : kind == 2 ? Canvas : Hull);
                }
            }
        }
    }

    static void Crate(CabinMesh m, int side, float y, float z, Color shell)
    {
        m.Box(new(side * .793f, y + .183f, z), new(.402f, .366f, .714f), shell);
        m.Box(new(side * .793f, y + .397f, z), new(.435f, .068f, .752f), Graphite);
        m.Box(new(side * .581f, y + .245f, z), new(.029f, .084f, .243f), Rubber);
        m.Box(new(side * .582f, y + .118f, z), new(.024f, .068f, .164f), Hull);
        for (int s = -1; s <= 1; s += 2)
        {
            m.Box(new(side * .793f, y + .218f, z + s * .254f), new(.45f, .436f, .054f), Steel);
            m.Box(new(side * .559f, y + .336f, z + s * .254f), new(.032f, .09f, .087f), Graphite);
        }
    }

    static void Hatch(CabinMesh m)
    {
        m.Box(new(0, 1.925f, -12.7f), new(2.12f, 1.91f, .1f), Steel);
        m.Box(new(0, 1.913f, -12.602f), new(1.341f, 1.801f, .113f), Graphite);
        for (int s = -1; s <= 1; s += 2)
        {
            m.Box(new(s * .282f, 1.905f, -12.531f), new(.549f, 1.587f, .068f), Hull);
            m.Box(new(s * .492f, 1.904f, -12.486f), new(.094f, 1.564f, .03f), Orange);
            m.Box(new(s * .394f, 1.906f, -12.488f), new(.03f, .914f, .028f), Graphite);
            for (int j = -1; j <= 1; j += 2)
                m.Box(new(s * .484f, 1.893f + j * .474f, -12.455f), new(.172f, .091f, .062f), Steel);
        }
        m.Box(new(0, 2.505f, -12.474f), new(.763f, .215f, .061f), Graphite);
        m.Text("AFT", new(0, 2.501f, -12.438f), .123f, Hull, yaw: 180);
        m.Box(new(0, 2.742f, -12.52f), new(.559f, .047f, .067f), Amber);
        Vector3 hub = new(0, 1.907f, -12.384f);
        m.Box(hub + new Vector3(0, 0, -.065f), new(.149f, .149f, .196f), Graphite);
        Vector3 previous = hub + Vector3.right * .254f;
        for (int i = 1; i <= 12; i++)
        {
            float angle = Mathf.PI * i / 6;
            Vector3 point = hub + new Vector3(Mathf.Cos(angle), Mathf.Sin(angle), 0) * .254f;
            m.Bar(previous, point, .045f, Orange);
            if (i % 3 == 0) m.Bar(hub, point, .031f, Steel);
            previous = point;
        }
    }
}

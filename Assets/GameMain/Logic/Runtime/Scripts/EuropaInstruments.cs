using UnityEngine;
using static CabinMesh;

internal sealed class EuropaInstruments
{
    readonly Transform thermal, battery, tach;
    public Transform Yoke { get; }
    readonly GameObject illumination;
    readonly GameObject[] gears = new GameObject[3];
    readonly GameObject[,] digits = new GameObject[6, 10];
    readonly int[] shown = { -1, -1, -1, -1, -1, -1 };
    int gear = -1;

    public EuropaInstruments(Transform rover, Material material, System.Collections.Generic.List<MeshRenderer> fittings)
    {
        var shell = new CabinMesh(fittings);
        shell.Box(new(0, 1.51f, 2.53f), new(1.88f, .54f, .30f), Graphite);
        shell.Box(new(0, 1.81f, 2.527f), new(1.9f, .065f, .302f), Rubber);
        shell.Box(new(0,1.807f,2.371f),new(1.83f,.023f,.027f),Titanium);
        shell.Box(new(0,1.834f,2.417f),new(1.84f,.021f,.052f),Graphite);
        for(int i=-3;i<=3;i++)
        {
            float x=i*.25f;
            shell.Box(new(x,1.843f,2.54f),new(.233f,.006f,.132f),Graphite);
            for(int j=-3;j<=3;j++)
                shell.Box(new(x,1.847f,2.54f+j*.015f),new(.211f,.004f,.008f),Rubber);
        }
        shell.Box(new(0, 1.46f, 2.307f), new(1.86f, .255f, .185f), Graphite);
        shell.Box(new(0, 1.32f, 2.294f), new(1.87f, .056f, .19f), Steel, -14);
        shell.Box(new(0, 1.49f, 2.19f), new(.58f, .176f, .059f), Rubber);
        shell.Box(new(0, 1.582f, 2.15f), new(.162f, .105f, .25f), Graphite, 24);
        shell.Box(new(0, 1.62f, 2.085f), new(.173f, .117f, .038f), Steel, 28);
        for (int side = -1; side <= 1; side += 2)
        {
            shell.Box(new(side * .608f, 1.45f, 2.204f), new(.61f, .16f, .064f), Hull);
            shell.Box(new(side * .617f, 1.455f, 2.17f), new(.2f, .045f, .014f), Rubber);
            shell.Box(new(side * .617f, 1.461f, 2.162f), new(.166f, .013f, .004f), Steel);
            shell.Box(new(side*.617f,1.468f,2.155f),new(.157f,.014f,.022f),Titanium);
            shell.Text(side<0?"EMERGENCY":"SERVICE",new(side*.617f,1.403f,2.17f),.014f,Graphite);
            for(int k=-1;k<=1;k+=2)
            {
                shell.Bolt(side*.883f,1.45f+k*.052f,2.171f,.008f);
                shell.Bolt(side*.332f,1.45f+k*.052f,2.171f);
            }
            float knob = side*.797f;
            shell.Dial(new(knob,1.45f,2.174f),.058f,.009f,Graphite,36);
            shell.Dial(new(knob,1.45f,2.165f),.044f,.012f,Steel,36);
            shell.Dial(new(knob,1.45f,2.154f),.036f,.024f,Rubber,36);
            shell.Dial(new(knob,1.45f,2.13f),.029f,.007f,Titanium);
            for(int k=-6;k<=6;k++)
            {
                float angle=k*21*Mathf.Deg2Rad;
                shell.Box(new(knob+.051f*Mathf.Sin(angle),1.45f+.051f*Mathf.Cos(angle),2.164f),
                    new(.0025f, k%3 == 0 ? .01f : .005f, .002f), Hull,0,0,-k*21);
            }
            shell.Box(new(knob+.01f*side,1.465f,2.121f),new(.005f,.022f,.004f),Orange,0,0,-side*34);
            for (int k = 0; k < 4; k++)
                shell.Box(new(side * (.36f + .029f * k), 1.45f, 2.17f), new(.013f, .064f, .006f), Orange, 0, 0, -25 * side);
        }
        shell.Bake(rover, material, "Dash / crash rail");

        // All fascia coordinates share the same inclined plane, including the moving indicators.
        var face = new CabinMesh(fittings);
        var lit = new CabinMesh();
        face.Box(new(0, 0, .076f), new(1.89f, .266f, .146f), Graphite);
        face.Box(new(0, 0, .002f), new(.796f, .257f, .052f), Steel);
        face.Box(new(0, 0, -.015f), new(.78f, .243f, .032f), Rubber);
        face.Box(new(0, 0, -.032f), new(.74f, .206f, .005f), Glass);
        face.Box(new(0,.107f,-.034f),new(.748f,.006f,.012f),Titanium);
        face.Box(new(0,-.108f,-.034f),new(.748f,.005f,.009f),Steel);
        face.Box(new(0, .123f, -.03f), new(.808f, .023f, .094f), Graphite, -9);
        face.Box(new(0, -.12f, -.029f), new(.788f, .018f, .045f), Graphite, 15);
        for (int side = -1; side <= 1; side += 2)
        {
            Wing(face, lit, side);
            for (int row = -1; row <= 1; row += 2)
                face.Bolt(side*.382f,row*.092f,-.032f,.0065f);
        }
        foreach (float x in new[] { -.152f, .039f, .138f })
            face.Box(new(x, 0, -.035f), new(.002f, .158f, .002f), Steel);
        lit.Text("HDG", new(-.26f, .068f, -.039f), .021f, Cyan);
        lit.Text("M/S", new(-.057f, .068f, -.039f), .021f, White);
        lit.Text("GEAR", new(.088f, .068f, -.039f), .018f, White);
        lit.Box(new(-.024f, -.04f, -.039f), new(.011f, .011f, .004f), Cyan);
        lit.Box(new(-.26f, -.068f, -.039f), new(.005f, .02f, .004f), Amber);
        for (int k = -8; k <= 8; k++)
            if (k != 0) lit.Box(new(-.26f + k * .01f, -.072f, -.039f), new(.002f, k % 4 == 0 ? .016f : .008f, .003f), White);
        lit.Text("THERMAL", new(.242f, .067f, -.039f), .019f, Amber);
        lit.Text("POWER", new(.242f, -.02f, -.039f), .019f, Cyan);
        var panel = face.Bake(rover, material, "Dash / flight deck").transform;
        panel.localPosition = new(0, 1.69f, 2.302f);
        panel.localRotation = Quaternion.Euler(22, 0, 0);
        thermal = Gauge(lit, panel, material, "Thermal reserve", .164f, .029f, .156f, .023f, Amber);
        battery = Gauge(lit, panel, material, "Power reserve", .164f, -.059f, .156f, .023f, Cyan);
        tach = Gauge(lit, panel, material, "Velocity", -.13f, -.072f, .146f, .008f, Cyan);
        illumination = lit.Bake(panel, material, "Instrument lighting");
        thermal.SetParent(illumination.transform, false);
        battery.SetParent(illumination.transform, false);
        tach.SetParent(illumination.transform, false);
        for (int i = 0; i < 3; i++)
        {
            var glyph = new CabinMesh();
            string label = i == 0 ? "R" : i == 1 ? "N" : "D";
            glyph.Text(label, new(.088f, -.006f, -.039f), .069f, i == 0 ? Amber : Cyan);
            gears[i] = glyph.Bake(illumination.transform, material, label);
            gears[i].SetActive(false);
        }
        Numerals(illumination.transform, material, 0, White, -.316f, -.26f, -.204f);
        Numerals(illumination.transform, material, 3, Cyan, -.112f, -.056f, .009f);
        illumination.SetActive(false);
        Yoke = BuildYoke(rover, material, face);
    }

    static void Wing(CabinMesh face, CabinMesh lit, int side)
    {
        float bank = side * .56f, vent = side * .811f;
        face.Box(new(bank, 0, -.006f), new(.293f, .24f, .034f), Hull);
        face.Box(new(bank, -.012f, -.024f), new(.264f, .167f, .009f), Graphite);
        face.Text(side < 0 ? "ENV / 01" : "AUX / 02", new(bank, .094f, -.026f), .019f, Rubber);
        for (int s=-1;s<=1;s+=2)
        {
            face.Bolt(bank+s*.123f,.092f,-.023f);
            face.Bolt(bank+s*.123f,-.105f,-.023f);
        }
        for (int i = -1; i <= 1; i++)
        {
            float x = bank + i * .08f;
            face.Box(new(x, -.02f, -.033f), new(.047f, .092f, .012f), Rubber);
            face.Box(new(x, -.02f, -.046f), new(.034f, .064f, .027f), Steel, i == side ? -23 : 23);
            face.Box(new(x, i == side ? -.044f : .004f, -.061f), new(.04f, .019f, .018f), i == 0 ? Orange : Hull);
            string label = side < 0 ? (i < 0 ? "O2" : i == 0 ? "HEAT" : "FAN")
                                    : (i < 0 ? "COM" : i == 0 ? "PWR" : "AUX");
            face.Text(label, new(x,-.081f,-.03f),.011f,Hull);
            for(int r=-1;r<=1;r++)
                face.Box(new(x+r*.009f,i==side?-.044f:.004f,-.071f),new(.002f,.014f,.002f),Titanium);
            lit.Box(new(x, .045f, -.031f), new(.031f, .008f, .005f), i == side ? Amber : Cyan);
        }
        for (int i = -3; i <= 3; i += 2)
        {
            float x = bank + i * .04f;
            face.Box(new(x, -.024f, -.044f), new(.009f, .112f, .032f), Steel);
            face.Box(new(x, -.024f, -.061f), new(.009f, .085f, .019f), Steel);
        }
        face.Box(new(vent, 0, -.004f), new(.168f, .226f, .034f), Steel);
        face.Box(new(vent, 0, -.021f), new(.15f, .204f, .01f), Recess);
        for (int i = -4; i <= 4; i++)
            face.Box(new(vent, i * .021f, -.035f), new(.144f, .008f, .026f), Graphite, -26);
        face.Box(new(vent, 0, -.05f), new(.01f, .202f, .01f), Titanium);
        face.Box(new(vent,.008f,-.055f),new(.058f,.025f,.018f),Steel);
        face.Box(new(vent,.008f,-.066f),new(.037f,.005f,.004f),Rubber);
        face.Box(new(side * .925f, 0, -.005f), new(.036f, .254f, .063f), Orange, 0, 17 * side);
    }

    static Transform Gauge(CabinMesh lit, Transform panel, Material material, string name, float x, float y, float width, float height, Color color)
    {
        lit.Box(new(x + width / 2, y, -.036f), new(width, height, .002f), Graphite);
        for (int i = 1; i < 10; i++)
            lit.Box(new(x + width * i / 10, y, -.043f), new(.002f, height + .001f, .002f), Rubber);
        var fill = new CabinMesh();
        fill.Box(new(width / 2, 0, 0), new(width, height, .003f), color);
        var bar = fill.Bake(panel, material, name).transform;
        bar.localPosition = new(x, y, -.039f);
        return bar;
    }

    // Share each numeral mesh across the three positions. Only one renderer per position is live.
    void Numerals(Transform parent, Material material, int first, Color color, float left, float middle, float right)
    {
        int[] segments = { 0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f };
        for (int n = 0; n < 10; n++)
        {
            var glyph = new CabinMesh();
            for (int s = 0; s < 7; s++)
            {
                if ((segments[n] & (1 << s)) == 0) continue;
                bool horizontal = s == 0 || s == 3 || s == 6;
                float x = horizontal ? 0 : s < 3 ? .019f : -.019f;
                float y = s == 0 ? .038f : s == 3 ? -.038f : s == 6 ? 0 : s == 1 || s == 5 ? .019f : -.019f;
                glyph.Box(new(x, y, 0), horizontal ? new(.033f, .008f, .003f) : new(.008f, .028f, .003f), color);
            }
            var source = glyph.Bake(parent, material, n.ToString());
            source.SetActive(false);
            for (int slot = 0; slot < 3; slot++)
            {
                var digit = slot == 0 ? source : Object.Instantiate(source, parent, false);
                digit.transform.localPosition = new(slot == 0 ? left : slot == 1 ? middle : right, -.004f, -.039f);
                digits[first + slot, n] = digit;
            }
        }
    }

    static Transform BuildYoke(Transform rover, Material material, CabinMesh rim)
    {
        rim.Box(Vector3.zero, new(.164f, .103f, .078f), Rubber);
        rim.Box(new(0, 0, -.04f), new(.138f, .08f, .022f), Steel);
        rim.Box(new(0, 0, -.053f), new(.117f, .064f, .009f), Graphite);
        rim.Text("E / 7", new(0, 0, -.06f), .018f, Hull);
        for (int side = -1; side <= 1; side += 2)
        {
            rim.Bar(new(.06f * side, -.009f, 0), new(.205f * side, -.062f, 0), .044f, Steel);
            rim.Bar(new(.069f * side, -.009f, -.022f), new(.197f * side, -.056f, -.022f), .016f, Graphite);
            rim.Box(new(.21f * side, 0, 0), new(.052f, .169f, .058f), Rubber, 0, 0, -side * 7);
            for (int k = -3; k <= 3; k++)
                rim.Box(new((.21f + k * .002f) * side, k * .016f, 0), new(.055f, .005f, .06f), Graphite, 0, 0, -side * 7);
            rim.Box(new(.22f * side, .07f, 0), new(.056f, .016f, .061f), Orange, 0, 0, -side * 7);
            rim.Box(new(.182f * side, .045f, -.008f), new(.046f, .047f, .048f), Graphite, 0, 0, -side * 18);
            rim.Dial(new(.18f*side,.047f,-.03f),.018f,.008f,Titanium);
            rim.Dial(new(.18f*side,.047f,-.038f),.012f,.005f,side<0?Orange:Hull);
            rim.Bolt(.059f*side,.029f,-.052f,.004f);
            rim.Bolt(.059f*side,-.029f,-.052f,.004f);
            rim.Box(new(.223f*side,.084f,.003f),new(.06f,.017f,.064f),Graphite,0,0,-side*7);
        }
        var wheel = rim.Bake(rover, material, "Drive yoke").transform;
        wheel.localPosition = new(0, 1.68f, 2.06f);
        wheel.localRotation = Quaternion.Euler(28, 0, 0);
        return wheel;
    }

    void Display(int slot, int value)
    {
        if (shown[slot] == value) return;
        if (shown[slot] >= 0) digits[slot, shown[slot]].SetActive(false);
        digits[slot, value].SetActive(true);
        shown[slot] = value;
    }

    public void Tick(float speed, float heading, float heat, float power, float steer)
    {
        int degrees = Mathf.RoundToInt(heading) % 360;
        int tenths = Mathf.Min(999, Mathf.RoundToInt(Mathf.Abs(speed) * 10));
        Display(0, degrees / 100);
        Display(1, degrees / 10 % 10);
        Display(2, degrees % 10);
        Display(3, tenths / 100);
        Display(4, tenths / 10 % 10);
        Display(5, tenths % 10);
        int next = speed < 0 ? 0 : speed > 0 ? 2 : 1;
        if (gear != next)
        {
            if (gear >= 0) gears[gear].SetActive(false);
            gears[next].SetActive(true);
            gear = next;
        }
        thermal.localScale = new(heat, 1, 1);
        battery.localScale = new(power, 1, 1);
        tach.localScale = new(Mathf.Clamp01(Mathf.Abs(speed) / EuropaConvoy.MaxSpeed), 1, 1);
        Yoke.localRotation = Quaternion.Euler(28, 0, -steer * 24);
        if (!illumination.activeSelf) illumination.SetActive(true);
    }
}

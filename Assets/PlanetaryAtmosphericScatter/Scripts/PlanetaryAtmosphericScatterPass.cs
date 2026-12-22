using UnityEngine;
using UnityEngine.Rendering.HighDefinition;
using UnityEngine.Rendering;
using UnityEngine.Experimental.Rendering;

class PlanetaryAtmosphericScatterPass : CustomPass
{
    #region Private Params
    const int TRANSMITTANCE_WIDTH = 256;
    const int TRANSMITTANCE_HEIGHT = 64;
    const int TRANSMITTANCE_CHANNELS = 3;

    const int IRRADIANCE_WIDTH = 64;
    const int IRRADIANCE_HEIGHT = 16;
    const int IRRADIANCE_CHANNELS = 3;

    const int INSCATTER_WIDTH = 256;
    const int INSCATTER_HEIGHT = 128;
    const int INSCATTER_DEPTH = 32;
    const int INSCATTER_CHANNELS = 4;
    
    private ComputeShader m_writeData;

    private RenderTexture m_transmittance;
    private RenderTexture m_inscatter;
    private RenderTexture m_irradiance;
    private Material m_atmosphereImageEffect;

    private PlanetaryAtmosphericScatterCtrl mCtrl;
    private Camera camera;
    private RTHandle mTempBuffer;
    #endregion
    
    protected override void Setup(ScriptableRenderContext renderContext, CommandBuffer cmd)
    {
        Application.runInBackground = false;
        
        //  创建预计算RT
        CreateTextures();
        //  拷贝数据到Texture里
        CopyDataToTextures();
        //  初始化材质
        InitMaterial(m_atmosphereImageEffect);
        //  更新材质贴图
        UpdateMaterialTextures(m_atmosphereImageEffect);
        
        // Define the outline buffer
        mTempBuffer = RTHandles.Alloc(
            Vector2.one, TextureXR.slices, dimension: TextureXR.dimension,
            colorFormat: GraphicsFormat.B10G11R11_UFloatPack32,
// We don't need alpha for this effect
            useDynamicScale: true, name: "TempBuffer"
        );
        
    }

    protected override void Execute(CustomPassContext ctx)
    {
        this.name = "PlanetaryAtmosphericScatter";
        camera = ctx.hdCamera.camera;
        
        //  不是挂脚本那个相机就返回掉
        mCtrl = camera.GetComponent<PlanetaryAtmosphericScatterCtrl>();
        if(mCtrl == null)
            return;

        Render(ctx);
    }

    private void Render(CustomPassContext ctx)
    {
        if(m_atmosphereImageEffect == null)
            return;
        
        UpdateMat(m_atmosphereImageEffect);
        camera.farClipPlane = Mathf.Max(mCtrl.MinViewDistance,(camera.transform.position - camera.transform.position.normalized * (mCtrl.RG * mCtrl.Scale / 3f)).magnitude);

        UpdateRenderBuffer(ctx);
    }
    
    protected override void Cleanup()
    {
        CoreUtils.Destroy(m_atmosphereImageEffect);
        mTempBuffer.Release();
    }

    #region Functions

    private bool CheckMaterial()
    {
        if (m_atmosphereImageEffect == null)
            m_atmosphereImageEffect = new Material(Shader.Find("PlanetaryAtmosphericScatter"));
        
        if (m_atmosphereImageEffect == null)
            return false;

        return true;
    }
    
    //  创建预计算的RT
    private void CreateTextures()
    {
        m_transmittance = new RenderTexture(TRANSMITTANCE_WIDTH, TRANSMITTANCE_HEIGHT, 0, RenderTextureFormat.ARGBHalf)
        {
            wrapMode = TextureWrapMode.Clamp, filterMode = FilterMode.Bilinear, enableRandomWrite = true
        };
        m_transmittance.Create();

        m_inscatter = new RenderTexture(INSCATTER_WIDTH, INSCATTER_HEIGHT, 0, RenderTextureFormat.ARGBHalf)
        {
            volumeDepth = INSCATTER_DEPTH,
            wrapMode = TextureWrapMode.Clamp,
            filterMode = FilterMode.Bilinear,
            dimension = TextureDimension.Tex3D,
            enableRandomWrite = true
        };
        m_inscatter.Create();

        m_irradiance = new RenderTexture(IRRADIANCE_WIDTH, IRRADIANCE_HEIGHT, 0, RenderTextureFormat.ARGBHalf)
        {
            wrapMode = TextureWrapMode.Clamp, filterMode = FilterMode.Bilinear, enableRandomWrite = true
        };
        m_irradiance.Create();
    }
    
    //  拷贝数据到Texture里
    private void CopyDataToTextures()
    {
        //Transmittance is responsible for the change in the sun color as it moves
        //The raw file is a 2D array of 32 bit floats with a range of 0 to 1
        string path = Application.streamingAssetsPath + "/Textures/transmittance.raw";
        ComputeBuffer buffer = new ComputeBuffer(TRANSMITTANCE_WIDTH * TRANSMITTANCE_HEIGHT, sizeof(float) * TRANSMITTANCE_CHANNELS);
        CBUtility.WriteIntoRenderTexture(m_transmittance, TRANSMITTANCE_CHANNELS, path, buffer, m_writeData);
        buffer.Release();

        //Inscatter is responsible for the change in the sky color as the sun moves
        //The raw file is a 4D array of 32 bit floats with a range of 0 to 1.589844
        //As there is not such thing as a 4D texture the data is packed into a 3D texture 
        //and the shader manually performs the sample for the 4th dimension
        path = Application.streamingAssetsPath + "/Textures/inscatter.raw";
        buffer = new ComputeBuffer(INSCATTER_WIDTH * INSCATTER_HEIGHT * INSCATTER_DEPTH, sizeof(float) * INSCATTER_CHANNELS);
        CBUtility.WriteIntoRenderTexture(m_inscatter, INSCATTER_CHANNELS, path, buffer, m_writeData);
        buffer.Release();

        //The raw file is a 2D array of 32 bit floats with a range of 0 to 1
        path = Application.streamingAssetsPath + "/Textures/irradiance.raw";
        buffer = new ComputeBuffer(IRRADIANCE_WIDTH * IRRADIANCE_HEIGHT, sizeof(float) * IRRADIANCE_CHANNELS);
        CBUtility.WriteIntoRenderTexture(m_irradiance, IRRADIANCE_CHANNELS, path, buffer, m_writeData);
        buffer.Release();
    }
    
    //  初始化材质
    void InitMaterial(Material mat)
    {
        if(CheckMaterial())
            return;
        
        if(mCtrl == null)
            return;
        
        //Consts, best leave these alone
        mat?.SetFloat("M_PI", Mathf.PI);
        mat?.SetFloat("SCALE", mCtrl.Scale);
        mat?.SetFloat("Rg", 6360.0f * mCtrl.Scale);
        mat?.SetFloat("Rt", 6420.0f * mCtrl.Scale);
        mat?.SetFloat("Rl", 6421.0f * mCtrl.Scale);
        mat?.SetFloat("RES_R", 32.0f);
        mat?.SetFloat("RES_MU", 128.0f);
        mat?.SetFloat("RES_MU_S", 32.0f);
        mat?.SetFloat("RES_NU", 8.0f);
        mat?.SetFloat("SUN_INTENSITY", mCtrl.SunIntensity);
        mat?.SetVector("SUN_DIR", mCtrl.Sun.transform.forward * -1.0f);
    }
    
    //  更新材质贴图
    void UpdateMaterialTextures(Material mat)
    {
        if(CheckMaterial())
            return;
        
        if(m_atmosphereImageEffect == null)
            return;
        
        mat?.SetTexture("_Transmittance", m_transmittance);
        mat?.SetTexture("_Inscatter", m_inscatter);
        mat?.SetTexture("_Irradiance", m_irradiance);
    }

    //  更新材质
    void UpdateMat(Material mat)
    {
        if(CheckMaterial())
            return;
        
        if(m_atmosphereImageEffect == null)
            return;
        
        mat.SetVector("betaR", mCtrl.BetaR / mCtrl.Scale);
        mat.SetFloat("mieG", mCtrl.MieG);
        mat.SetVector("SUN_DIR", mCtrl.Sun.transform.forward * -1);
        mat.SetFloat("SUN_INTENSITY", mCtrl.SunIntensity);
        mat.SetVector("EARTH_POS", mCtrl.EarthPos);
        mat.SetVector("CAMERA_POS", camera.transform.position);
        mat.SetVector("betaMSca",(Vector4.one * 4e-3f)/mCtrl.Scale);
        mat.SetVector("betaMEx",(Vector4.one * 4e-3f * 0.9f)/mCtrl.Scale);

        mat.SetFloat("SCALE", mCtrl.Scale);
        mat.SetFloat("Rg", mCtrl.RG * mCtrl.Scale);
        mat.SetFloat("Rt", mCtrl.RT * mCtrl.Scale);
        mat.SetFloat("Rl", mCtrl.RL * mCtrl.Scale);
        mat.SetFloat("HR", mCtrl.HR * mCtrl.Scale);
        mat.SetFloat("HM", mCtrl.HM * mCtrl.Scale);
    }

    //  更新RenderBuffer
    private void UpdateRenderBuffer(CustomPassContext ctx)
    {
        // Matrix4x4 P = camera.projectionMatrix;
        // Vector4 CamScreenDir = new Vector4(1f / P[0], 1f / P[5], 1f, 1f);
        // cmd.SetGlobalVector("_CamScreenDir", CamScreenDir);
        // Matrix4x4 viewProjInverse = (camera.projectionMatrix * camera.worldToCameraMatrix).inverse;
        // cmd.SetGlobalMatrix("_ViewProjectInverse", viewProjInverse);
        // Matrix4x4 CameraInv = camera.cameraToWorldMatrix.inverse;
        // cmd.SetGlobalMatrix("_CameraInv", CameraInv);
        // cmd.SetGlobalMatrix("_ViewMatrix", camera.worldToCameraMatrix);
        // cmd.SetGlobalFloat("_FarPlane", camera.farClipPlane);

        //  画到TempBuffer上
        CustomPassUtils.Copy(ctx, ctx.cameraColorBuffer, mTempBuffer);

        CoreUtils.SetRenderTarget(ctx.cmd, ctx.cameraColorBuffer, ClearFlag.None);
        ctx.propertyBlock.SetTexture("_MainTex",mTempBuffer);
        CoreUtils.DrawFullScreen(ctx.cmd, m_atmosphereImageEffect, ctx.propertyBlock, shaderPassId: 1);
    }

    #endregion
}
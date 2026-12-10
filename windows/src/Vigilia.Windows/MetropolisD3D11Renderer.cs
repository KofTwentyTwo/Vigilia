using System.Drawing.Imaging;
using System.Globalization;
using System.Numerics;
using System.Runtime.InteropServices;
using SharpGen.Runtime;
using Vigilia.Core;
using Vortice;
using Vortice.Direct2D1;
using Vortice.Direct3D;
using Vortice.Direct3D11;
using Vortice.DirectWrite;
using Vortice.DXGI;
using Vortice.Mathematics;
using D2D1AlphaMode = Vortice.DCommon.AlphaMode;
using D2D1FactoryType = Vortice.Direct2D1.FactoryType;
using D2D1PixelFormat = Vortice.DCommon.PixelFormat;
using D3D11Blend = Vortice.Direct3D11.Blend;
using D3D11BlendDescription = Vortice.Direct3D11.BlendDescription;
using D3D11BlendOperation = Vortice.Direct3D11.BlendOperation;
using D3D11FeatureLevel = Vortice.Direct3D.FeatureLevel;
using D3D11FillMode = Vortice.Direct3D11.FillMode;
using D3D11InputElementDescription = Vortice.Direct3D11.InputElementDescription;
using D3D11MapFlags = Vortice.Direct3D11.MapFlags;
using DWriteFontStretch = Vortice.DirectWrite.FontStretch;
using DWriteFontStyle = Vortice.DirectWrite.FontStyle;
using DWriteFontWeight = Vortice.DirectWrite.FontWeight;
using DWriteTextAlignment = Vortice.DirectWrite.TextAlignment;

namespace Vigilia.Windows;

internal sealed class MetropolisD3D11Renderer : IDisposable
{
   private static readonly (string Verb, string Project, string Summary)[] s_fallbackOpsRows =
   [
      ("EXEC", "Vigilia", "d3d11-4xmsaa-pbr-interior-mapping pipeline online"),
      ("EDIT", "Vigilia", "windows/src/Vigilia.Windows/MetropolisShaders.cs"),
      ("AGENT", "Fleet", "listening on SSE http://127.0.0.1:19773/v1/stream"),
      ("TOOL", "Vigilia", "real-entity constellation + translucent optical links"),
      ("CHKPT", "Vigilia", "fleet citadels synchronized with tailscale peers"),
   ];

   private readonly MetropolisSceneData _scene;
   private readonly PacketInstanceData[] _packetInstances;
   private readonly string _fontFamilyName;
   private readonly uint _hdrMsaaSampleCount;

   private readonly ID3D11Device _device;
   private readonly ID3D11DeviceContext _context;
   private readonly IDXGISwapChain1 _swapChain;
   private readonly Format _swapChainFormat;
   private readonly bool _isHdrActive;
   private readonly float _hdrPaperWhiteScale;
   private readonly float _hdrPeakScale;
   private readonly ID2D1Factory1 _d2dFactory;
   private readonly ID2D1Device _d2dDevice;
   private readonly ID2D1DeviceContext _d2dContext;
   private readonly IDWriteFactory _dwriteFactory;
   private readonly ID2D1SolidColorBrush _brush;

   private ID3D11VertexShader _fullscreenVs = null!;
   private ID3D11PixelShader _skyPs = null!;
   private ID3D11VertexShader _buildingVs = null!;
   private ID3D11PixelShader _buildingPs = null!;
   private ID3D11InputLayout _buildingLayout = null!;
   private ID3D11VertexShader _floorVs = null!;
   private ID3D11PixelShader _floorPs = null!;
   private ID3D11InputLayout _floorLayout = null!;
   private ID3D11VertexShader _highwayVs = null!;
   private ID3D11PixelShader _highwayPs = null!;
   private ID3D11InputLayout _highwayLayout = null!;
   private ID3D11VertexShader _packetVs = null!;
   private ID3D11PixelShader _packetPs = null!;
   private ID3D11InputLayout _packetLayout = null!;
   private ID3D11VertexShader _fxVs = null!;
   private ID3D11PixelShader _fxPs = null!;
   private ID3D11InputLayout _fxLayout = null!;
   private ID3D11PixelShader _brightPassPs = null!;
   private ID3D11PixelShader _blurPs = null!;
   private ID3D11PixelShader _compositePs = null!;

   private ID3D11RasterizerState _rasterCullBack = null!;
   private ID3D11RasterizerState _rasterCullFront = null!;
   private ID3D11RasterizerState _rasterCullNone = null!;
   private ID3D11DepthStencilState _depthDisabled = null!;
   private ID3D11DepthStencilState _depthReadWrite = null!;
   private ID3D11DepthStencilState _depthReadOnly = null!;
   private ID3D11BlendState _blendOpaque = null!;
   private ID3D11BlendState _blendAdditive = null!;
   private ID3D11SamplerState _linearClampSampler = null!;

   private ID3D11Buffer _skyCb = null!;
   private ID3D11Buffer _buildingCb = null!;
   private ID3D11Buffer _floorCb = null!;
   private ID3D11Buffer _highwayCb = null!;
   private ID3D11Buffer _packetCb = null!;
   private ID3D11Buffer _fxCb = null!;
   private ID3D11Buffer _blurCb = null!;
   private ID3D11Buffer _compositeCb = null!;

   private ID3D11Buffer _floorVb = null!;
   private ID3D11Buffer _fxQuadVb = null!;
   private ID3D11Buffer _packetQuadVb = null!;
   private ID3D11Buffer _packetInstanceVb = null!;

   // Dynamically resolution-scaled DirectWrite formats (cached by viewport height)
   private IDWriteTextFormat _labelBoldFont = null!;
   private IDWriteTextFormat _missionTitleFont = null!;
   private IDWriteTextFormat _sectionHeaderFont = null!;
   private IDWriteTextFormat _fleetNodeFont = null!;
   private IDWriteTextFormat _fleetMetricFont = null!;
   private IDWriteTextFormat _agentFont = null!;
   private IDWriteTextFormat _streamFont = null!;
   private IDWriteTextFormat _bannerFont = null!;
   private IDWriteTextFormat _hotkeyFont = null!;
   private float _cachedUiScale = -1f;

   private ID3D11Buffer? _heroTowersVb;
   private ID3D11Buffer? _heroTowersIb;
   private int _heroTowersIndexCount;
   private ID3D11Buffer? _ribbonVb;
   private ID3D11Buffer? _ribbonIb;
   private int _ribbonIndexCount;
   private MetropolisDynamicWorld? _dynamicWorld;
   private string _dynamicTopologyKey = string.Empty;
   private int _activePacketCount;
   private readonly float[] _smoothedHot = new float[16];
   private float _lastElapsedSeconds = -1f;

   private ID3D11RenderTargetView? _backBufferRtv;
   private ID2D1Bitmap1? _d2dTargetBitmap;

   private RenderTargetBundle? _hdrTarget;
   private RenderTargetBundle? _reflTarget;
   private RenderTargetBundle? _bloomTightA;
   private RenderTargetBundle? _bloomTightB;
   private RenderTargetBundle? _bloomWideA;
   private RenderTargetBundle? _bloomWideB;

   private int _width;
   private int _height;
   private bool _disposed;

   public MetropolisD3D11Renderer(nint hwnd, int width, int height, string fontFamilyName)
   {
      _width = Math.Max(16, width);
      _height = Math.Max(16, height);
      _fontFamilyName = fontFamilyName;
      _scene = MetropolisSceneBuilder.BuildScene();
      _packetInstances = new PacketInstanceData[MetropolisSceneBuilder.PacketCount];

      (_device, _context) = CreateD3D11Device();
      _hdrMsaaSampleCount = ProbeMsaaSampleCount(_device);

      using IDXGIDevice dxgiDevice = _device.QueryInterface<IDXGIDevice>();
      using IDXGIAdapter adapter = dxgiDevice.GetAdapter();
      using IDXGIFactory2 factory = adapter.GetParent<IDXGIFactory2>();

      bool displayHdrEnabled = DetectHdrDisplay(adapter);
      (_swapChain, _swapChainFormat, _isHdrActive) = CreateSwapChain(factory, _device, hwnd, _width, _height, displayHdrEnabled);
      _hdrPaperWhiteScale = 2.15f;
      _hdrPeakScale = _isHdrActive ? 4.50f : 0.0f;
      factory.MakeWindowAssociation(hwnd, WindowAssociationFlags.IgnoreAll);

      _d2dFactory = D2D1.D2D1CreateFactory<ID2D1Factory1>(D2D1FactoryType.SingleThreaded);
      _d2dDevice = _d2dFactory.CreateDevice(dxgiDevice);
      _d2dContext = _d2dDevice.CreateDeviceContext(DeviceContextOptions.None);
      _d2dContext.TextAntialiasMode = Vortice.Direct2D1.TextAntialiasMode.Grayscale;
      _dwriteFactory = DWrite.DWriteCreateFactory<IDWriteFactory>();
      _brush = _d2dContext.CreateSolidColorBrush(new Color4(1f, 1f, 1f, 1f));

      EnsureScaledFonts();
      InitializeShadersAndLayouts();
      InitializePipelineStates();
      InitializeConstantAndGeometryBuffers();
      CreateSizeDependentResources();
   }

   public void Resize(int width, int height)
   {
      if(_disposed)
      {
         return;
      }

      int safeW = Math.Max(16, width);
      int safeH = Math.Max(16, height);
      if(safeW == _width && safeH == _height)
      {
         return;
      }

      _width = safeW;
      _height = safeH;

      DisposeSizeDependentResources();
      _context.OMSetRenderTargets(ReadOnlySpan<ID3D11RenderTargetView>.Empty);
      _context.Flush();
      _swapChain.ResizeBuffers(0, (uint)_width, (uint)_height, _swapChainFormat, SwapChainFlags.None);
      if(_isHdrActive)
      {
         TryApplyScRgbColorSpace(_swapChain);
      }

      EnsureScaledFonts();
      CreateSizeDependentResources();
   }

   public void Render(
      float elapsedSeconds,
      VigiliaSnapshot? snapshot,
      TelemetryConnectionState connectionState,
      CyberdeckPalette palette,
      MetropolisCameraMode cameraMode,
      MonitorRole role,
      bool redacted,
      bool forceBottleneckSpike,
      bool forceNightWatch,
      bool showDevHotkeys,
      bool isPreview,
      DisplaySpanViewport? displaySpan = null)
   {
      if(!RenderFrameInternal(
         elapsedSeconds,
         snapshot,
         connectionState,
         palette,
         cameraMode,
         role,
         redacted,
         forceBottleneckSpike,
         forceNightWatch,
         showDevHotkeys,
         isPreview,
         displaySpan))
      {
         return;
      }

      _swapChain.Present(1, PresentFlags.None);
   }

   public void RenderAndSavePng(
      string outputPath,
      float elapsedSeconds,
      VigiliaSnapshot? snapshot,
      TelemetryConnectionState connectionState,
      CyberdeckPalette palette,
      MetropolisCameraMode cameraMode,
      MonitorRole role,
      bool redacted,
      bool forceBottleneckSpike,
      bool forceNightWatch,
      bool showDevHotkeys,
      DisplaySpanViewport? displaySpan = null)
   {
      if(!RenderFrameInternal(
         elapsedSeconds,
         snapshot,
         connectionState,
         palette,
         cameraMode,
         role,
         redacted,
         forceBottleneckSpike,
         forceNightWatch,
         showDevHotkeys,
         isPreview: false,
         displaySpan))
      {
         throw new InvalidOperationException("Renderer is not initialized for offscreen capture.");
      }

      _context.Flush();
      SaveBackBufferToPng(outputPath);
   }

   private bool RenderFrameInternal(
      float elapsedSeconds,
      VigiliaSnapshot? snapshot,
      TelemetryConnectionState connectionState,
      CyberdeckPalette palette,
      MetropolisCameraMode cameraMode,
      MonitorRole role,
      bool redacted,
      bool forceBottleneckSpike,
      bool forceNightWatch,
      bool showDevHotkeys,
      bool isPreview,
      DisplaySpanViewport? displaySpan)
   {
      if(_disposed || _backBufferRtv is null || _hdrTarget is null || _reflTarget is null)
      {
         return false;
      }

      DisplaySpanViewport span = displaySpan ?? DisplaySpanViewport.SingleScreen(_width, _height);
      bool isNightWatch = forceNightWatch || (snapshot is not null && snapshot.IsNightWatch);
      float nightFactor = isNightWatch ? 1.0f : 0.0f;
      float luminanceScale = isNightWatch ? CyberdeckPalette.NightWatchLuminanceMultiplier : 1.0f;
      float spikeAmp = forceBottleneckSpike ? 1.0f : 0.0f;
      MetropolisThemeColors theme = palette.ToMetropolisColors();

      IReadOnlyList<MetropolisHeroBinding> heroBindings = MetropolisSceneBuilder.BindHeroNodes(snapshot, redacted, forceBottleneckSpike);
      UpdateSmoothedThermalEnvelopes(heroBindings, elapsedSeconds);
      EnsureDynamicWorld(heroBindings);
      UpdateDynamicPackets(heroBindings, elapsedSeconds, theme, spikeAmp, nightFactor);

      CameraPose baseCam = MetropolisCamera.GetPose(elapsedSeconds, cameraMode, role);
      CameraPose cam = MetropolisCamera.ApplyCanvasZoomOut(baseCam, span);
      (_, _, Matrix4x4 vp, Matrix4x4 invVp) = MetropolisCamera.CreateViewProjection(cam, span);

      RenderWorldPass(_reflTarget, vp, invVp, cam.Eye, -1.0f, theme, heroBindings, elapsedSeconds, spikeAmp, nightFactor);
      RenderWorldPass(_hdrTarget, vp, invVp, cam.Eye, 1.0f, theme, heroBindings, elapsedSeconds, spikeAmp, nightFactor);
      _hdrTarget.ResolveIfNeeded(_context);

      RunPostProcess(elapsedSeconds, nightFactor, luminanceScale, span.VirtualUvRect);

      _context.OMSetRenderTargets(ReadOnlySpan<ID3D11RenderTargetView>.Empty);
      if(!isPreview || _width >= 320)
      {
         RenderDirect2DOverlay(
            vp,
            span,
            theme,
            heroBindings,
            snapshot,
            connectionState,
            elapsedSeconds,
            isNightWatch,
            redacted,
            showDevHotkeys,
            cameraMode,
            palette.Name);
      }

      return true;
   }

   private void SaveBackBufferToPng(string outputPath)
   {
      string? parentDir = Path.GetDirectoryName(outputPath);
      if(!string.IsNullOrEmpty(parentDir))
      {
         Directory.CreateDirectory(parentDir);
      }

      using ID3D11Texture2D backBuffer = _swapChain.GetBuffer<ID3D11Texture2D>(0);
      var stagingDesc = new Texture2DDescription
      {
         Width = (uint)_width,
         Height = (uint)_height,
         MipLevels = 1,
         ArraySize = 1,
         Format = _swapChainFormat,
         SampleDescription = new SampleDescription(1, 0),
         Usage = ResourceUsage.Staging,
         BindFlags = BindFlags.None,
         CPUAccessFlags = CpuAccessFlags.Read,
         MiscFlags = ResourceOptionFlags.None,
      };

      using ID3D11Texture2D staging = _device.CreateTexture2D(stagingDesc);
      _context.CopyResource(staging, backBuffer);

      MappedSubresource mapped = _context.Map(staging, 0, MapMode.Read, D3D11MapFlags.None);
      try
      {
         using var bitmap = new Bitmap(_width, _height, PixelFormat.Format32bppArgb);
         BitmapData bmpData = bitmap.LockBits(
            new Rectangle(0, 0, _width, _height),
            ImageLockMode.WriteOnly,
            PixelFormat.Format32bppArgb);
         try
         {
            if(_swapChainFormat == Format.R16G16B16A16_Float)
            {
               CopyMappedHdrRowsToSrgb(mapped, bmpData, _width, _height, _hdrPaperWhiteScale);
            }
            else
            {
               CopyMappedRows(mapped, bmpData, _width, _height);
            }
         }
         finally
         {
            bitmap.UnlockBits(bmpData);
         }

         bitmap.Save(outputPath, ImageFormat.Png);
      }
      finally
      {
         _context.Unmap(staging, 0);
      }
   }

   private static unsafe void CopyMappedHdrRowsToSrgb(MappedSubresource mapped, BitmapData bmpData, int width, int height, float paperWhite)
   {
      float invWhite = 1f / MathF.Max(0.5f, paperWhite);
      byte* srcBase = (byte*)mapped.DataPointer;
      byte* dstBase = (byte*)bmpData.Scan0;
      for(int y = 0; y < height; y++)
      {
         var srcRow = (Half*)(srcBase + (y * mapped.RowPitch));
         byte* dstRow = dstBase + (y * bmpData.Stride);
         for(int x = 0; x < width; x++)
         {
            int si = x * 4;
            int di = x * 4;
            float r = Math.Clamp((float)srcRow[si] * invWhite, 0f, 1f);
            float g = Math.Clamp((float)srcRow[si + 1] * invWhite, 0f, 1f);
            float b = Math.Clamp((float)srcRow[si + 2] * invWhite, 0f, 1f);
            dstRow[di] = (byte)MathF.Round(MathF.Pow(b, 1f / 2.2f) * 255f);
            dstRow[di + 1] = (byte)MathF.Round(MathF.Pow(g, 1f / 2.2f) * 255f);
            dstRow[di + 2] = (byte)MathF.Round(MathF.Pow(r, 1f / 2.2f) * 255f);
            dstRow[di + 3] = 255;
         }
      }
   }

   private static unsafe void CopyMappedRows(MappedSubresource mapped, BitmapData bmpData, int width, int height)
   {
      int rowBytes = width * 4;
      byte* srcBase = (byte*)mapped.DataPointer;
      byte* dstBase = (byte*)bmpData.Scan0;
      for(int y = 0; y < height; y++)
      {
         Buffer.MemoryCopy(
            srcBase + (y * mapped.RowPitch),
            dstBase + (y * bmpData.Stride),
            rowBytes,
            rowBytes);
      }
   }

   private static float ComputeUiScale(float referenceHeight) => Math.Clamp(referenceHeight / 1080.0f, 0.72f, 2.4f);

   private void EnsureScaledFonts(float? referenceHeight = null)
   {
      float uiScale = ComputeUiScale(referenceHeight ?? _height);
      if(MathF.Abs(uiScale - _cachedUiScale) < 0.01f)
      {
         return;
      }

      DisposeScaledFonts();
      _cachedUiScale = uiScale;

      _labelBoldFont = CreateTextFormat(_fontFamilyName, 13.0f * uiScale, DWriteFontWeight.Bold);
      _missionTitleFont = CreateTextFormat(_fontFamilyName, 18.0f * uiScale, DWriteFontWeight.Bold);
      _sectionHeaderFont = CreateTextFormat(_fontFamilyName, 12.0f * uiScale, DWriteFontWeight.Bold);
      _fleetNodeFont = CreateTextFormat(_fontFamilyName, 13.5f * uiScale, DWriteFontWeight.Bold);
      _fleetMetricFont = CreateTextFormat(_fontFamilyName, 12.0f * uiScale, DWriteFontWeight.SemiBold);
      _agentFont = CreateTextFormat(_fontFamilyName, 14.0f * uiScale, DWriteFontWeight.SemiBold);
      _streamFont = CreateTextFormat(_fontFamilyName, 13.5f * uiScale, DWriteFontWeight.Medium);

      _bannerFont = CreateTextFormat(_fontFamilyName, 18.0f * uiScale, DWriteFontWeight.Bold);
      _bannerFont.TextAlignment = DWriteTextAlignment.Center;

      _hotkeyFont = CreateTextFormat(_fontFamilyName, 11.0f * uiScale, DWriteFontWeight.Medium);
      _hotkeyFont.TextAlignment = DWriteTextAlignment.Trailing;
   }

   private void DisposeScaledFonts()
   {
      if(_cachedUiScale < 0f)
      {
         return;
      }

      _labelBoldFont.Dispose();
      _missionTitleFont.Dispose();
      _sectionHeaderFont.Dispose();
      _fleetNodeFont.Dispose();
      _fleetMetricFont.Dispose();
      _agentFont.Dispose();
      _streamFont.Dispose();
      _bannerFont.Dispose();
      _hotkeyFont.Dispose();
      _cachedUiScale = -1f;
   }

   private void InitializeShadersAndLayouts()
   {
      ReadOnlyMemory<byte> fullVs = MetropolisShaders.Compile(MetropolisShaders.FullscreenVertexSource, "MainVS", "vs_5_0", "FullscreenVS");
      _fullscreenVs = _device.CreateVertexShader(fullVs.Span);
      _skyPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.SkyPixelSource, "MainPS", "ps_5_0", "SkyPS").Span);

      ReadOnlyMemory<byte> bldVs = MetropolisShaders.Compile(MetropolisShaders.BuildingVertexSource, "MainVS", "vs_5_0", "BuildingVS");
      _buildingVs = _device.CreateVertexShader(bldVs.Span);
      _buildingPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.BuildingPixelSource, "MainPS", "ps_5_0", "BuildingPS").Span);
      _buildingLayout = _device.CreateInputLayout(
      [
         new D3D11InputElementDescription("POSITION", 0, Format.R32G32B32_Float, 0, 0),
         new D3D11InputElementDescription("NORMAL", 0, Format.R32G32B32_Float, 12, 0),
         new D3D11InputElementDescription("TEXCOORD", 0, Format.R32G32_Float, 24, 0),
         new D3D11InputElementDescription("TEXCOORD", 1, Format.R32G32B32A32_Float, 32, 0),
      ],
      bldVs.Span);

      ReadOnlyMemory<byte> floorVs = MetropolisShaders.Compile(MetropolisShaders.FloorVertexSource, "MainVS", "vs_5_0", "FloorVS");
      _floorVs = _device.CreateVertexShader(floorVs.Span);
      _floorPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.FloorPixelSource, "MainPS", "ps_5_0", "FloorPS").Span);
      _floorLayout = _device.CreateInputLayout([new D3D11InputElementDescription("POSITION", 0, Format.R32G32B32_Float, 0, 0)], floorVs.Span);

      InitializeTransitAndPostShaders();
   }

   private void InitializeTransitAndPostShaders()
   {
      ReadOnlyMemory<byte> hwyVs = MetropolisShaders.Compile(MetropolisShaders.HighwayVertexSource, "MainVS", "vs_5_0", "HighwayVS");
      _highwayVs = _device.CreateVertexShader(hwyVs.Span);
      _highwayPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.HighwayPixelSource, "MainPS", "ps_5_0", "HighwayPS").Span);
      _highwayLayout = _device.CreateInputLayout(
      [
         new D3D11InputElementDescription("POSITION", 0, Format.R32G32B32_Float, 0, 0),
         new D3D11InputElementDescription("TEXCOORD", 0, Format.R32G32_Float, 12, 0),
         new D3D11InputElementDescription("TEXCOORD", 1, Format.R32_Float, 20, 0),
         new D3D11InputElementDescription("TEXCOORD", 2, Format.R32_Float, 24, 0),
         new D3D11InputElementDescription("TEXCOORD", 3, Format.R32_Float, 28, 0),
         new D3D11InputElementDescription("TEXCOORD", 4, Format.R32_Float, 32, 0),
      ],
      hwyVs.Span);

      ReadOnlyMemory<byte> pktVs = MetropolisShaders.Compile(MetropolisShaders.PacketVertexSource, "MainVS", "vs_5_0", "PacketVS");
      _packetVs = _device.CreateVertexShader(pktVs.Span);
      _packetPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.PacketPixelSource, "MainPS", "ps_5_0", "PacketPS").Span);
      _packetLayout = _device.CreateInputLayout(
      [
         new D3D11InputElementDescription("POSITION", 0, Format.R32G32_Float, 0, 0, InputClassification.PerVertexData, 0),
         new D3D11InputElementDescription("TEXCOORD", 0, Format.R32G32B32_Float, 0, 1, InputClassification.PerInstanceData, 1),
         new D3D11InputElementDescription("TEXCOORD", 1, Format.R32G32B32_Float, 12, 1, InputClassification.PerInstanceData, 1),
         new D3D11InputElementDescription("TEXCOORD", 2, Format.R32G32_Float, 24, 1, InputClassification.PerInstanceData, 1),
         new D3D11InputElementDescription("TEXCOORD", 3, Format.R32G32B32A32_Float, 32, 1, InputClassification.PerInstanceData, 1),
      ],
      pktVs.Span);

      ReadOnlyMemory<byte> fxVs = MetropolisShaders.Compile(MetropolisShaders.FxVertexSource, "MainVS", "vs_5_0", "FxVS");
      _fxVs = _device.CreateVertexShader(fxVs.Span);
      _fxPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.FxPixelSource, "MainPS", "ps_5_0", "FxPS").Span);
      _fxLayout = _device.CreateInputLayout(
      [
         new D3D11InputElementDescription("POSITION", 0, Format.R32G32B32_Float, 0, 0),
         new D3D11InputElementDescription("TEXCOORD", 0, Format.R32G32_Float, 12, 0),
      ],
      fxVs.Span);

      _brightPassPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.BrightPassPixelSource, "MainPS", "ps_5_0", "BrightPassPS").Span);
      _blurPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.BlurPixelSource, "MainPS", "ps_5_0", "BlurPS").Span);
      _compositePs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.CompositePixelSource, "MainPS", "ps_5_0", "CompositePS").Span);
   }

   private void InitializePipelineStates()
   {
      bool msaaEnabled = _hdrMsaaSampleCount > 1;
      _rasterCullBack = _device.CreateRasterizerState(new RasterizerDescription(CullMode.Back, D3D11FillMode.Solid) { FrontCounterClockwise = true, MultisampleEnable = msaaEnabled });
      _rasterCullFront = _device.CreateRasterizerState(new RasterizerDescription(CullMode.Front, D3D11FillMode.Solid) { FrontCounterClockwise = true, MultisampleEnable = msaaEnabled });
      _rasterCullNone = _device.CreateRasterizerState(new RasterizerDescription(CullMode.None, D3D11FillMode.Solid) { FrontCounterClockwise = true, MultisampleEnable = msaaEnabled });

      _depthDisabled = _device.CreateDepthStencilState(DepthStencilDescription.None);
      _depthReadWrite = _device.CreateDepthStencilState(new DepthStencilDescription(true, DepthWriteMask.All, ComparisonFunction.LessEqual));
      _depthReadOnly = _device.CreateDepthStencilState(new DepthStencilDescription(true, DepthWriteMask.Zero, ComparisonFunction.LessEqual));

      _blendOpaque = _device.CreateBlendState(D3D11BlendDescription.Opaque);
      var addBlend = new D3D11BlendDescription
      {
         AlphaToCoverageEnable = false,
         IndependentBlendEnable = false,
      };
      addBlend.RenderTarget[0] = new RenderTargetBlendDescription
      {
         BlendEnable = true,
         SourceBlend = D3D11Blend.SourceAlpha,
         DestinationBlend = D3D11Blend.One,
         BlendOperation = D3D11BlendOperation.Add,
         SourceBlendAlpha = D3D11Blend.One,
         DestinationBlendAlpha = D3D11Blend.One,
         BlendOperationAlpha = D3D11BlendOperation.Add,
         RenderTargetWriteMask = ColorWriteEnable.All,
      };
      _blendAdditive = _device.CreateBlendState(addBlend);
      _linearClampSampler = _device.CreateSamplerState(SamplerDescription.LinearClamp);
   }

   private void InitializeConstantAndGeometryBuffers()
   {
      _skyCb = CreateConstantBuffer<SkyConstants>();
      _buildingCb = CreateConstantBuffer<BuildingConstants>();
      _floorCb = CreateConstantBuffer<FloorConstants>();
      _highwayCb = CreateConstantBuffer<HighwayConstants>();
      _packetCb = CreateConstantBuffer<PacketConstants>();
      _fxCb = CreateConstantBuffer<FxConstants>();
      _blurCb = CreateConstantBuffer<BlurConstants>();
      _compositeCb = CreateConstantBuffer<CompositeConstants>();

      const float FloorExtent = 960f;
      Vector3[] floorVerts =
      [
         new(-FloorExtent, 0f, FloorExtent), new(FloorExtent, 0f, FloorExtent), new(FloorExtent, 0f, -FloorExtent),
         new(-FloorExtent, 0f, FloorExtent), new(FloorExtent, 0f, -FloorExtent), new(-FloorExtent, 0f, -FloorExtent),
      ];
      _floorVb = _device.CreateBuffer<Vector3>(floorVerts, BindFlags.VertexBuffer);

      FxQuadVertex[] fxQuadVerts =
      [
         new(new Vector3(-1f, -1f, 0f), new Vector2(0f, 0f)), new(new Vector3(1f, -1f, 0f), new Vector2(1f, 0f)), new(new Vector3(1f, 1f, 0f), new Vector2(1f, 1f)),
         new(new Vector3(-1f, -1f, 0f), new Vector2(0f, 0f)), new(new Vector3(1f, 1f, 0f), new Vector2(1f, 1f)), new(new Vector3(-1f, 1f, 0f), new Vector2(0f, 1f)),
      ];
      _fxQuadVb = _device.CreateBuffer<FxQuadVertex>(fxQuadVerts, BindFlags.VertexBuffer);

      Vector2[] pktQuadVerts = [new(-1f, -1f), new(1f, -1f), new(1f, 1f), new(-1f, -1f), new(1f, 1f), new(-1f, 1f)];
      _packetQuadVb = _device.CreateBuffer<Vector2>(pktQuadVerts, BindFlags.VertexBuffer);
      _packetInstanceVb = _device.CreateBuffer(new BufferDescription(
         (uint)(_packetInstances.Length * Marshal.SizeOf<PacketInstanceData>()),
         BindFlags.VertexBuffer,
         ResourceUsage.Dynamic,
         CpuAccessFlags.Write));
   }

   private void EnsureDynamicWorld(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      string key = MetropolisSceneBuilder.ComputeTopologyKey(bindings);
      if(string.Equals(key, _dynamicTopologyKey, StringComparison.Ordinal) && _dynamicWorld is not null)
      {
         return;
      }

      _heroTowersVb?.Dispose();
      _heroTowersIb?.Dispose();
      _heroTowersVb = null;
      _heroTowersIb = null;
      _heroTowersIndexCount = 0;

      _ribbonVb?.Dispose();
      _ribbonIb?.Dispose();
      _ribbonVb = null;
      _ribbonIb = null;
      _ribbonIndexCount = 0;

      MetropolisDynamicWorld world = MetropolisSceneBuilder.BuildDynamicWorld(bindings);
      if(world.BuildingsMesh.Indices.Length > 0)
      {
         _heroTowersVb = _device.CreateBuffer(world.BuildingsMesh.Vertices.Span, BindFlags.VertexBuffer);
         _heroTowersIb = _device.CreateBuffer(world.BuildingsMesh.Indices.Span, BindFlags.IndexBuffer);
         _heroTowersIndexCount = world.BuildingsMesh.Indices.Length;
      }

      if(world.ConnectionsMesh.RibbonIndices.Length > 0)
      {
         _ribbonVb = _device.CreateBuffer(world.ConnectionsMesh.RibbonVertices.Span, BindFlags.VertexBuffer);
         _ribbonIb = _device.CreateBuffer(world.ConnectionsMesh.RibbonIndices.Span, BindFlags.IndexBuffer);
         _ribbonIndexCount = world.ConnectionsMesh.RibbonIndices.Length;
      }

      _dynamicWorld = world;
      _dynamicTopologyKey = key;
   }

   private void UpdateDynamicPackets(
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float elapsedSeconds,
      MetropolisThemeColors theme,
      float spikeAmp,
      float nightFactor)
   {
      if(_dynamicWorld is null || _dynamicWorld.PacketFleet.Count == 0)
      {
         _activePacketCount = 0;
         return;
      }

      _activePacketCount = Math.Min(_packetInstances.Length, _dynamicWorld.PacketFleet.Count);
      MetropolisSceneBuilder.UpdatePacketInstances(
         _packetInstances.AsSpan(0, _activePacketCount),
         _dynamicWorld.PacketFleet,
         _dynamicWorld.Routes,
         heroBindings,
         elapsedSeconds,
         theme,
         spikeAmp,
         nightFactor);
      UploadDynamicPacketInstances();
   }

   private void UploadDynamicPacketInstances()
   {
      if(_activePacketCount <= 0)
      {
         return;
      }

      MappedSubresource mapped = _context.Map(_packetInstanceVb, 0, MapMode.WriteDiscard, D3D11MapFlags.None);
      try
      {
         unsafe
         {
            var dest = new Span<PacketInstanceData>((void*)mapped.DataPointer, _activePacketCount);
            _packetInstances.AsSpan(0, _activePacketCount).CopyTo(dest);
         }
      }
      finally
      {
         _context.Unmap(_packetInstanceVb, 0);
      }
   }

   private void RenderWorldPass(
      RenderTargetBundle target,
      Matrix4x4 vp,
      Matrix4x4 invVp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float time,
      float spikeAmp,
      float nightFactor)
   {
      _context.OMSetRenderTargets(target.Rtv, target.Dsv);
      _context.RSSetViewport(new Viewport(0f, 0f, target.Width, target.Height, 0f, 1f));
      _context.ClearRenderTargetView(target.Rtv, new Color4(0f, 0f, 0f, 1f));
      if(target.Dsv is not null)
      {
         _context.ClearDepthStencilView(target.Dsv, DepthStencilClearFlags.Depth, 1.0f, 0);
      }

      DrawSkyDomePass(invVp, camPos, mirrorY, theme, time, spikeAmp, nightFactor);
      DrawBuildingsAndViaductsPass(vp, camPos, mirrorY, theme, heroBindings, time, spikeAmp, nightFactor);
      if(mirrorY > 0f && _reflTarget is not null)
      {
         DrawWetPcbFloorPass(vp, camPos, theme, time, spikeAmp, nightFactor);
      }

      DrawHighwaysAndPacketsPass(vp, camPos, mirrorY, theme, heroBindings, time, spikeAmp, nightFactor);
      RenderHolographicFx(vp, camPos, mirrorY, theme, heroBindings, time, spikeAmp, nightFactor);

      _context.OMSetBlendState(_blendOpaque);
      _context.OMSetDepthStencilState(_depthReadWrite);
   }

   private void DrawSkyDomePass(Matrix4x4 invVp, Vector3 camPos, float mirrorY, MetropolisThemeColors theme, float time, float spikeAmp, float nightFactor)
   {
      _context.OMSetDepthStencilState(_depthDisabled);
      _context.OMSetBlendState(_blendOpaque);
      _context.RSSetState(_rasterCullNone);
      _context.IASetInputLayout(null);
      _context.IASetPrimitiveTopology(PrimitiveTopology.TriangleList);
      _context.VSSetShader(_fullscreenVs);
      _context.PSSetShader(_skyPs);

      var skyData = new SkyConstants
      {
         InvVP = invVp,
         CamPosTime = new Vector4(camPos, time),
         Params = new Vector4(mirrorY, nightFactor, spikeAmp, 0f),
         SkyZenith = new Vector4(theme.SkyZenith, 1f),
         SkyHorizon = new Vector4(theme.SkyHorizon, 1f),
         Primary = new Vector4(theme.Primary, 1f),
         Crimson = new Vector4(theme.Crimson, 1f),
         Secondary = new Vector4(theme.Secondary, 1f),
      };
      _context.UpdateSubresource(in skyData, _skyCb);
      _context.PSSetConstantBuffer(0, _skyCb);
      _context.Draw(3, 0);
   }

   private void DrawBuildingsAndViaductsPass(
      Matrix4x4 vp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float time,
      float spikeAmp,
      float nightFactor)
   {
      _context.OMSetDepthStencilState(_depthReadWrite);
      _context.RSSetState(mirrorY < 0f ? _rasterCullFront : _rasterCullBack);
      _context.IASetInputLayout(_buildingLayout);
      _context.VSSetShader(_buildingVs);
      _context.PSSetShader(_buildingPs);

      var bldData = new BuildingConstants
      {
         VP = vp,
         CamPosTime = new Vector4(camPos, time),
         Params = new Vector4(mirrorY, spikeAmp, nightFactor, 0f),
         SkyZenith = new Vector4(theme.SkyZenith, 1f),
         SkyHorizon = new Vector4(theme.SkyHorizon, 1f),
         FogColor = new Vector4(theme.FogColor, 1f),
         MetalBase = new Vector4(theme.MetalBase, 1f),
         Primary = new Vector4(theme.Primary, 1f),
         Bright = new Vector4(theme.Bright, 1f),
         Secondary = new Vector4(theme.Secondary, 1f),
         Amber = new Vector4(theme.Amber, 1f),
         Crimson = new Vector4(theme.Crimson, 1f),
         HeroLoads0 = new Vector4(GetLoad(heroBindings, 0), GetLoad(heroBindings, 1), GetLoad(heroBindings, 2), GetLoad(heroBindings, 3)),
         HeroLoads1 = new Vector4(GetLoad(heroBindings, 4), GetSmoothedHot(0), GetSmoothedHot(1), GetSmoothedHot(2)),
         HeroBottleneckB = new Vector4(GetSmoothedHot(3), GetSmoothedHot(4), 0f, 0f),
      };
      _context.UpdateSubresource(in bldData, _buildingCb);
      _context.VSSetConstantBuffer(0, _buildingCb);
      _context.PSSetConstantBuffer(0, _buildingCb);

      uint stride = (uint)Marshal.SizeOf<MetropolisVertex>();
      if(_heroTowersVb is not null && _heroTowersIb is not null && _heroTowersIndexCount > 0)
      {
         _context.IASetVertexBuffer(0, _heroTowersVb, stride);
         _context.IASetIndexBuffer(_heroTowersIb, Format.R32_UInt, 0);
         _context.DrawIndexed((uint)_heroTowersIndexCount, 0, 0);
      }
   }

   private void DrawWetPcbFloorPass(Matrix4x4 vp, Vector3 camPos, MetropolisThemeColors theme, float time, float spikeAmp, float nightFactor)
   {
      if(_reflTarget is null)
      {
         return;
      }

      _context.RSSetState(_rasterCullNone);
      _context.IASetInputLayout(_floorLayout);
      _context.VSSetShader(_floorVs);
      _context.PSSetShader(_floorPs);

      var floorData = new FloorConstants
      {
         VP = vp,
         CamPosTime = new Vector4(camPos, time),
         Params = new Vector4(spikeAmp, nightFactor, 0f, 0f),
         FloorBase = new Vector4(theme.FloorBase, 1f),
         SkyHorizon = new Vector4(theme.SkyHorizon, 1f),
         FogColor = new Vector4(theme.FogColor, 1f),
         Primary = new Vector4(theme.Primary, 1f),
         Bright = new Vector4(theme.Bright, 1f),
         Secondary = new Vector4(theme.Secondary, 1f),
         Amber = new Vector4(theme.Amber, 1f),
         Crimson = new Vector4(theme.Crimson, 1f),
      };
      _context.UpdateSubresource(in floorData, _floorCb);
      _context.VSSetConstantBuffer(0, _floorCb);
      _context.PSSetConstantBuffer(0, _floorCb);
      _context.PSSetShaderResource(0, _reflTarget.Srv);
      _context.PSSetSampler(0, _linearClampSampler);
      _context.IASetVertexBuffer(0, _floorVb, (uint)Marshal.SizeOf<Vector3>());
      _context.Draw(6, 0);
      _context.PSSetShaderResource(0, null!);
   }

   private void DrawHighwaysAndPacketsPass(
      Matrix4x4 vp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float time,
      float spikeAmp,
      float nightFactor)
   {
      _context.RSSetState(_rasterCullNone);
      _context.OMSetBlendState(_blendAdditive);
      _context.OMSetDepthStencilState(_depthReadOnly);
      _context.IASetInputLayout(_highwayLayout);
      _context.VSSetShader(_highwayVs);
      _context.PSSetShader(_highwayPs);

      float bottleneckBoost = (GetHot(heroBindings, 1) > 0.5f || spikeAmp > 0.2f) ? 1.0f : 0.25f;
      var hwyData = new HighwayConstants
      {
         VP = vp,
         CamPosTime = new Vector4(camPos, time),
         Params = new Vector4(mirrorY, spikeAmp, nightFactor, bottleneckBoost),
         Primary = new Vector4(theme.Primary, 1f),
         Bright = new Vector4(theme.Bright, 1f),
         Secondary = new Vector4(theme.Secondary, 1f),
         Amber = new Vector4(theme.Amber, 1f),
         Crimson = new Vector4(theme.Crimson, 1f),
         FogColor = new Vector4(theme.FogColor, 1f),
      };
      _context.UpdateSubresource(in hwyData, _highwayCb);
      _context.VSSetConstantBuffer(0, _highwayCb);
      _context.PSSetConstantBuffer(0, _highwayCb);
      if(_ribbonVb is not null && _ribbonIb is not null && _ribbonIndexCount > 0)
      {
         _context.IASetVertexBuffer(0, _ribbonVb, (uint)Marshal.SizeOf<HighwayRibbonVertex>());
         _context.IASetIndexBuffer(_ribbonIb, Format.R32_UInt, 0);
         _context.DrawIndexed((uint)_ribbonIndexCount, 0, 0);
      }

      if(_activePacketCount > 0)
      {
         _context.IASetInputLayout(_packetLayout);
         _context.VSSetShader(_packetVs);
         _context.PSSetShader(_packetPs);
         var pktData = new PacketConstants { VP = vp, CamPosMirror = new Vector4(camPos, mirrorY) };
         _context.UpdateSubresource(in pktData, _packetCb);
         _context.VSSetConstantBuffer(0, _packetCb);
         _context.IASetVertexBuffer(0, _packetQuadVb, (uint)Marshal.SizeOf<Vector2>());
         _context.IASetVertexBuffer(1, _packetInstanceVb, (uint)Marshal.SizeOf<PacketInstanceData>());
         _context.DrawInstanced(6, (uint)_activePacketCount, 0, 0);
      }
   }

   private void RenderHolographicFx(
      Matrix4x4 vp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float time,
      float spikeAmp,
      float nightFactor)
   {
      _context.IASetInputLayout(_fxLayout);
      _context.VSSetShader(_fxVs);
      _context.PSSetShader(_fxPs);
      _context.IASetVertexBuffer(0, _fxQuadVb, (uint)Marshal.SizeOf<FxQuadVertex>());

      DrawShockwaveAndOrbitalRings(vp, camPos, mirrorY, theme, heroBindings, time, spikeAmp);
      if(mirrorY > 0f)
      {
         DrawGodRaysAndMistPlumes(vp, camPos, mirrorY, theme, time, spikeAmp, nightFactor);
      }

      foreach(MetropolisHeroBinding binding in heroBindings)
      {
         if(!binding.IsOffline)
         {
            continue;
         }

         var beaconPos = new Vector3(binding.Slot.Position.X, binding.Slot.Height + 3.4f, binding.Slot.Position.Z);
         Matrix4x4 model = MetropolisSceneBuilder.CreateBillboardMatrix(beaconPos, camPos, 13.5f, 13.5f);
         DrawFxQuad(vp, model, camPos, mirrorY, time, spikeAmp, 1.0f, new Vector3(1.0f, 0.12f, 0.05f), new Vector3(1.0f, 0.85f, 0.80f), fxType: 4);
      }
   }

   private void DrawShockwaveAndOrbitalRings(
      Matrix4x4 vp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float time,
      float spikeAmp)
   {
      foreach(MetropolisHeroBinding binding in heroBindings)
      {
         if(binding.IsOffline || binding.IsSatellite)
         {
            continue;
         }

         float hotFade = GetSmoothedHot(binding.Slot.SlotIndex);
         if(hotFade <= 0.004f)
         {
            continue;
         }

         float radiusScale = 0.78f + (0.22f * hotFade);
         float towerScale = Math.Clamp(binding.Slot.Radius / 10.0f, 0.72f, 1.38f);
         float h = binding.Slot.Height;
         Vector3 pos = binding.Slot.Position;
         (float Y, float Radius, float Tx, float Tz, float Phase)[] rings =
         [
            (h * 0.36f, (30.0f + (spikeAmp * 6.0f)) * radiusScale * towerScale, 0.04f, -0.05f, 0.0f),
            (h * 0.43f, (39.0f + (spikeAmp * 8.0f)) * radiusScale * towerScale, -0.05f, 0.04f, 1.0f),
            (h * 0.50f, (24.0f + (spikeAmp * 5.0f)) * radiusScale * towerScale, 0.03f, 0.03f, 2.0f),
         ];

         foreach((float y, float radius, float tx, float tz, float phase) in rings)
         {
            Matrix4x4 model = MetropolisSceneBuilder.CreateHorizontalRingMatrix(pos.X, y, pos.Z, radius, tx, tz);
            DrawFxQuad(vp, model, camPos, mirrorY, time, spikeAmp, phase, theme.Crimson, new Vector3(1.0f, 0.24f, 0.03f), fxType: 0, fadeScale: hotFade);
         }
      }

      if(heroBindings.Count > 0 && !heroBindings[0].IsOffline)
      {
         MetropolisHeroSlot wsSlot = heroBindings[0].Slot;
         Vector3 wsPos = wsSlot.Position;
         float h = wsSlot.Height;
         float rScale = Math.Clamp(wsSlot.Radius / 10.5f, 0.75f, 1.35f);
         (float Y, float Radius, float Tx, float Tz, float Phase)[] wsRings =
         [
            (h * 0.90f, 14.5f * rScale, 0.18f, -0.14f, 0.0f),
            (h * 0.95f, 11.8f * rScale, -0.22f, 0.16f, 1.4f),
            (h * 0.85f, 16.5f * rScale, 0.08f, 0.10f, 2.8f),
         ];

         foreach((float y, float radius, float tx, float tz, float phase) in wsRings)
         {
            Matrix4x4 model = MetropolisSceneBuilder.CreateHorizontalRingMatrix(wsPos.X, y, wsPos.Z, radius, tx, tz);
            DrawFxQuad(vp, model, camPos, mirrorY, time, spikeAmp, phase, theme.Primary, theme.Bright, fxType: 1);
         }
      }
   }

   private void DrawGodRaysAndMistPlumes(
      Matrix4x4 vp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      float time,
      float spikeAmp,
      float nightFactor)
   {
      foreach(GodRaySpec ray in _scene.GodRays)
      {
         Matrix4x4 model = MetropolisSceneBuilder.CreateGodRayMatrix(ray, camPos);
         DrawFxQuad(vp, model, camPos, mirrorY, time, spikeAmp, ray.Intensity * (1.0f - (nightFactor * 0.3f)), theme.GodRayColor, theme.Bright, fxType: 2);
      }

      foreach(MistPlumeSpec mp in _scene.MistPlumes)
      {
         Vector3 tint = ResolveMistTint(mp.Tint, theme);
         Matrix4x4 model = MetropolisSceneBuilder.CreateBillboardMatrix(mp.Position, camPos, mp.Scale, mp.Scale * 0.52f);
         DrawFxQuad(vp, model, camPos, mirrorY, time, spikeAmp, mp.Seed, tint, theme.SkyHorizon, fxType: 3);
      }
   }

   private void DrawFxQuad(
      Matrix4x4 vp,
      Matrix4x4 model,
      Vector3 camPos,
      float mirrorY,
      float time,
      float spikeAmp,
      float param,
      Vector3 colorA,
      Vector3 colorB,
      int fxType,
      float fadeScale = 1.0f)
   {
      var fxData = new FxConstants
      {
         VP = vp,
         Model = model,
         Params = new Vector4(mirrorY, time, spikeAmp, param),
         ColorAAndType = new Vector4(colorA, fxType),
         ColorB = new Vector4(colorB, fadeScale),
         CamPos = new Vector4(camPos, 0f),
      };
      _context.UpdateSubresource(in fxData, _fxCb);
      _context.VSSetConstantBuffer(0, _fxCb);
      _context.PSSetConstantBuffer(0, _fxCb);
      _context.Draw(6, 0);
   }

   private void UpdateSmoothedThermalEnvelopes(IReadOnlyList<MetropolisHeroBinding> bindings, float elapsedSeconds)
   {
      bool isFirstFrame = _lastElapsedSeconds < 0f;
      float dt = isFirstFrame ? 0f : Math.Clamp(elapsedSeconds - _lastElapsedSeconds, 0f, 0.25f);
      _lastElapsedSeconds = elapsedSeconds;

      Span<float> targets = stackalloc float[16];
      for(int i = 0; i < bindings.Count; i++)
      {
         MetropolisHeroBinding b = bindings[i];
         int slotIdx = b.Slot.SlotIndex;
         if(b.IsOffline || b.IsSatellite || slotIdx < 0 || slotIdx >= targets.Length)
         {
            continue;
         }

         float loadRamp = Math.Clamp((b.LoadFactor - 0.78f) / 0.12f, 0f, 1f);
         float smoothRamp = loadRamp * loadRamp * (3f - (2f * loadRamp));
         targets[slotIdx] = b.IsBottlenecked ? 1.0f : (smoothRamp * 0.55f);
      }

      for(int s = 0; s < _smoothedHot.Length; s++)
      {
         float target = targets[s];
         if(isFirstFrame)
         {
            _smoothedHot[s] = target;
            continue;
         }

         float rate = target > _smoothedHot[s] ? 0.85f : 0.42f;
         float step = 1.0f - MathF.Exp(-dt * rate);
         _smoothedHot[s] += (target - _smoothedHot[s]) * step;
         if(_smoothedHot[s] < 0.002f && target <= 0f)
         {
            _smoothedHot[s] = 0f;
         }
      }
   }

   private float GetSmoothedHot(int slotIndex) =>
      slotIndex >= 0 && slotIndex < _smoothedHot.Length ? _smoothedHot[slotIndex] : 0f;

   private void RunPostProcess(float time, float nightFactor, float luminanceScale, Vector4 virtualUvRect)
   {
      if(_hdrTarget is null || _bloomTightA is null || _bloomTightB is null || _bloomWideA is null || _bloomWideB is null || _backBufferRtv is null)
      {
         return;
      }

      _context.OMSetDepthStencilState(_depthDisabled);
      _context.OMSetBlendState(_blendOpaque);
      _context.RSSetState(_rasterCullNone);
      _context.IASetInputLayout(null);
      _context.IASetPrimitiveTopology(PrimitiveTopology.TriangleList);
      _context.VSSetShader(_fullscreenVs);
      _context.PSSetSampler(0, _linearClampSampler);

      _context.OMSetRenderTargets(_bloomTightA.Rtv);
      _context.RSSetViewport(new Viewport(0f, 0f, _bloomTightA.Width, _bloomTightA.Height, 0f, 1f));
      _context.PSSetShader(_brightPassPs);
      _context.PSSetShaderResource(0, _hdrTarget.Srv);
      _context.Draw(3, 0);
      _context.PSSetShaderResource(0, null!);

      _context.PSSetShader(_blurPs);
      RunBlurPass(_bloomTightA, _bloomTightB, 1.35f / _bloomTightA.Width, 0f);
      RunBlurPass(_bloomTightB, _bloomTightA, 0f, 1.35f / _bloomTightA.Height);
      RunBlurPass(_bloomTightA, _bloomWideA, 1.6f / _bloomWideA.Width, 0f);
      RunBlurPass(_bloomWideA, _bloomWideB, 0f, 1.6f / _bloomWideA.Height);
      RunBlurPass(_bloomWideB, _bloomWideA, 2.2f / _bloomWideA.Width, 0f);
      RunBlurPass(_bloomWideA, _bloomWideB, 0f, 2.2f / _bloomWideA.Height);

      _context.OMSetRenderTargets(_backBufferRtv);
      _context.RSSetViewport(new Viewport(0f, 0f, _width, _height, 0f, 1f));
      _context.PSSetShader(_compositePs);

      var compData = new CompositeConstants
      {
         Params = new Vector4(time, nightFactor, luminanceScale, _isHdrActive ? _hdrPeakScale : 0f),
         Resolution = new Vector4(_width, _height, _hdrPaperWhiteScale, 0f),
         VirtualUvRect = virtualUvRect,
      };
      _context.UpdateSubresource(in compData, _compositeCb);
      _context.PSSetConstantBuffer(0, _compositeCb);
      _context.PSSetShaderResource(0, _hdrTarget.Srv);
      _context.PSSetShaderResource(1, _bloomTightA.Srv);
      _context.PSSetShaderResource(2, _bloomWideB.Srv);
      _context.Draw(3, 0);

      _context.PSSetShaderResource(0, null!);
      _context.PSSetShaderResource(1, null!);
      _context.PSSetShaderResource(2, null!);
   }

   private void RunBlurPass(RenderTargetBundle source, RenderTargetBundle dest, float dirX, float dirY)
   {
      _context.OMSetRenderTargets(dest.Rtv);
      _context.RSSetViewport(new Viewport(0f, 0f, dest.Width, dest.Height, 0f, 1f));
      var blurData = new BlurConstants { Dir = new Vector4(dirX, dirY, 0f, 0f) };
      _context.UpdateSubresource(in blurData, _blurCb);
      _context.PSSetConstantBuffer(0, _blurCb);
      _context.PSSetShaderResource(0, source.Srv);
      _context.Draw(3, 0);
      _context.PSSetShaderResource(0, null!);
   }

   private void RenderDirect2DOverlay(
      Matrix4x4 vp,
      DisplaySpanViewport span,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      VigiliaSnapshot? snapshot,
      TelemetryConnectionState connectionState,
      float elapsedSeconds,
      bool isNightWatch,
      bool redacted,
      bool showDevHotkeys,
      MetropolisCameraMode cameraMode,
      string paletteName)
   {
      if(_d2dTargetBitmap is null)
      {
         return;
      }

      EnsureScaledFonts(span.ReferenceHeight);
      float uiScale = ComputeUiScale(span.ReferenceHeight);
      (float driftX, float driftY) = HudLayoutEngine.ComputeOledDrift(elapsedSeconds);
      float dim = isNightWatch ? CyberdeckPalette.NightWatchLuminanceMultiplier : 1.0f;
      (float overlayLeft, float overlayTop, float overlayW, float overlayH, bool overlayVisible, RawRectF exclusionZone) =
         ComputeRoamingOverlayBounds(span, uiScale, elapsedSeconds);

      _d2dContext.BeginDraw();
      try
      {
         _d2dContext.Transform = Matrix3x2.Identity;
         DrawHeroSpireCallouts(vp, theme, heroBindings, exclusionZone, uiScale, driftX, driftY, dim);
         if(overlayVisible && _width >= 640 && _height >= 360)
         {
            DrawSixtyPercentOverlay(theme, heroBindings, snapshot, overlayLeft, overlayTop, overlayW, overlayH, uiScale, elapsedSeconds, isNightWatch, redacted, dim);
         }

         if(connectionState == TelemetryConnectionState.Reconnecting && snapshot is null)
         {
            DrawDaemonReconnectingBanner(theme, uiScale, driftX, driftY, dim);
         }

         if(showDevHotkeys)
         {
            DrawDevHotkeyHint(theme, cameraMode, paletteName, uiScale, elapsedSeconds, dim);
         }
      }
      finally
      {
         _d2dContext.EndDraw();
      }
   }

   private (float Left, float Top, float Width, float Height, bool IsVisible, RawRectF ExclusionZone) ComputeRoamingOverlayBounds(
      DisplaySpanViewport span,
      float uiScale,
      float elapsedSeconds)
   {
      float margin = 28f * uiScale;
      float maxOverlayW = MathF.Max(320f, span.RoamWidth - (margin * 2f));
      float maxOverlayH = MathF.Max(220f, span.RoamHeight - (margin * 2f));
      float overlayW = MathF.Min(span.ReferenceWidth * 0.56f, maxOverlayW);
      float overlayH = MathF.Min(span.ReferenceHeight * 0.60f, maxOverlayH);

      (float virtualLeft, float virtualTop) = HudLayoutEngine.ComputeRoamingOverlayOrigin(span, overlayW, overlayH, margin, elapsedSeconds);
      float localLeft = virtualLeft - span.ScreenX;
      float localTop = virtualTop - span.ScreenY;

      float padX = 88f * uiScale;
      float padY = 56f * uiScale;
      bool isVisible = (localLeft + overlayW + padX > 0f)
         && (localLeft - padX < _width)
         && (localTop + overlayH + padY > 0f)
         && (localTop - padY < _height);

      float exPad = 32f * uiScale;
      RawRectF exclusionZone = isVisible
         ? new RawRectF(
            MathF.Max(0f, localLeft - exPad),
            MathF.Max(0f, localTop - exPad),
            MathF.Min(_width, localLeft + overlayW + exPad),
            MathF.Min(_height, localTop + overlayH + exPad))
         : new RawRectF(-100f, -100f, -99f, -99f);
      return (localLeft, localTop, overlayW, overlayH, isVisible, exclusionZone);
   }

   private void DrawSixtyPercentOverlay(
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      VigiliaSnapshot? snapshot,
      float leftX,
      float topY,
      float overlayW,
      float overlayH,
      float uiScale,
      float elapsedSeconds,
      bool isNightWatch,
      bool redacted,
      float dim)
   {
      // Sleek 4-sided feathered dark translucent veil floating behind the roaming overlay — ZERO chunky card borders!
      DrawFeatheredOverlayScrim(leftX, topY, overlayW, overlayH, uiScale, dim);

      float cursorY = topY;

      // BAND 1 (~15%): LIVE FLEET TELEMETRY ROW (all 5 fleet nodes + micro progress bars)
      cursorY = DrawFleetTelemetryBand(theme, heroBindings, snapshot, leftX, cursorY, overlayW, uiScale, elapsedSeconds, dim);

      // BAND 2 (~24%): MISSION DIGEST HEADLINE + UP TO 4 ACTIVE T3 THREADS / AGENTS
      cursorY = DrawMissionAndAgentsBand(theme, snapshot, leftX, cursorY + (14f * uiScale), overlayW, uiScale, elapsedSeconds, isNightWatch, redacted, dim);

      // BAND 3 (~61%): LIVE CODE, LOG & OPS STREAM (16-20 crisp resolution-scaled lines)
      float remainingH = MathF.Max(80f * uiScale, (topY + overlayH) - (cursorY + (12f * uiScale)));
      DrawLiveOpsStreamBand(theme, snapshot?.OpsStream ?? [], leftX, cursorY + (12f * uiScale), overlayW, remainingH, uiScale, elapsedSeconds, redacted, dim);
   }

   private void DrawFeatheredOverlayScrim(float leftX, float topY, float overlayW, float overlayH, float uiScale, float dim)
   {
      float padX = 56f * uiScale;
      float rawLeft = leftX - padX;
      float rawRight = leftX + overlayW + (84f * uiScale);
      float scrimLeft = MathF.Max(0f, rawLeft);
      float scrimRight = MathF.Min(_width, rawRight);
      if(scrimRight <= scrimLeft)
      {
         return;
      }

      float mainTop = MathF.Max(0f, topY - (12f * uiScale));
      float mainBottom = MathF.Min(_height, topY + overlayH + (14f * uiScale));

      // Seamless multi-band feathered top & bottom transitions so the floating veil glides cleanly anywhere across monitors
      const int FeatherBands = 6;
      float featherSpan = 40f * uiScale;
      float bandH = featherSpan / FeatherBands;
      for(int i = 0; i < FeatherBands; i++)
      {
         float t = (float)(i + 1) / (FeatherBands + 1);
         float alphaScale = t * t;
         float ty0 = MathF.Max(0f, mainTop - featherSpan + (i * bandH));
         float ty1 = MathF.Max(0f, mainTop - featherSpan + ((i + 1) * bandH));
         FillHorizontalFeatheredRect(rawLeft, rawRight, scrimLeft, scrimRight, ty0, ty1, dim * alphaScale);

         float by0 = MathF.Min(_height, mainBottom + ((FeatherBands - 1 - i) * bandH));
         float by1 = MathF.Min(_height, mainBottom + ((FeatherBands - i) * bandH));
         FillHorizontalFeatheredRect(rawLeft, rawRight, scrimLeft, scrimRight, by0, by1, dim * alphaScale);
      }

      FillHorizontalFeatheredRect(rawLeft, rawRight, scrimLeft, scrimRight, mainTop, mainBottom, dim);
   }

   private void FillHorizontalFeatheredRect(
      float gradLeft,
      float gradRight,
      float clipLeft,
      float clipRight,
      float y0,
      float y1,
      float alphaScale)
   {
      if(y1 <= y0 || clipRight <= clipLeft || gradRight <= gradLeft || alphaScale <= 0.005f)
      {
         return;
      }

      float baseR = _isHdrActive ? 0.0008f : 0.005f;
      float baseG = _isHdrActive ? 0.0016f : 0.010f;
      float baseB = _isHdrActive ? 0.0036f : 0.020f;
      GradientStop[] stops =
      [
         new(0.0f, new Color4(baseR, baseG, baseB, 0.0f)),
         new(0.09f, new Color4(baseR, baseG, baseB, 0.72f * alphaScale)),
         new(0.80f, new Color4(baseR, baseG, baseB, 0.56f * alphaScale)),
         new(0.93f, new Color4(baseR, baseG, baseB, 0.18f * alphaScale)),
         new(1.0f, new Color4(baseR, baseG, baseB, 0.0f)),
      ];
      using ID2D1GradientStopCollection stopCollection = _d2dContext.CreateGradientStopCollection(stops);
      var gradProps = new LinearGradientBrushProperties(new Vector2(gradLeft, y0), new Vector2(gradRight, y0));
      using ID2D1LinearGradientBrush scrimBrush = _d2dContext.CreateLinearGradientBrush(gradProps, stopCollection);
      _d2dContext.FillRectangle(new RawRectF(clipLeft, y0, clipRight, y1), scrimBrush);
   }

   private float DrawFleetTelemetryBand(
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      VigiliaSnapshot? snapshot,
      float leftX,
      float startY,
      float overlayW,
      float uiScale,
      float elapsedSeconds,
      float dim)
   {
      float headerH = 18f * uiScale;
      DrawShadowedText("FLEET TELEMETRY · TAILSCALE MESH", _sectionHeaderFont, leftX, startY, overlayW, headerH, ToColor4(theme.HudAccent, 0.90f * dim));
      _brush.Color = ToColor4(theme.HudAccent, 0.30f * dim);
      _d2dContext.DrawLine(new Vector2(leftX, startY + headerH), new Vector2(leftX + (overlayW * 0.96f), startY + headerH), _brush, 1.0f * uiScale);

      float rowY = startY + headerH + (7f * uiScale);
      var fleetNodes = new List<MetropolisHeroBinding>(heroBindings.Count);
      for(int i = 0; i < heroBindings.Count; i++)
      {
         if(!heroBindings[i].IsSatellite)
         {
            fleetNodes.Add(heroBindings[i]);
         }
      }

      int nodeCount = Math.Max(1, Math.Min(5, fleetNodes.Count));
      float colGap = 12f * uiScale;
      float colW = (overlayW - (colGap * (nodeCount - 1))) / nodeCount;
      float pulse = 0.60f + (0.40f * MathF.Sin(elapsedSeconds * 4.5f));

      for(int i = 0; i < nodeCount && i < fleetNodes.Count; i++)
      {
         MetropolisHeroBinding binding = fleetNodes[i];
         NodeTelemetry? rawNode = ResolveNodeTelemetry(snapshot, binding.Slot.SlotIndex);
         float colX = leftX + (i * (colW + colGap));
         DrawFleetNodeColumn(theme, binding, rawNode, colX, rowY, colW, uiScale, pulse, dim);
      }

      return rowY + (56f * uiScale);
   }

   private void DrawFleetNodeColumn(
      MetropolisThemeColors theme,
      MetropolisHeroBinding binding,
      NodeTelemetry? node,
      float x,
      float y,
      float colW,
      float uiScale,
      float pulse,
      float dim)
   {
      RgbaColor toneCol = ResolveToneColor(binding.Tone, theme);
      float dotR = 3.6f * uiScale;
      float dotAlpha = binding.IsBottlenecked ? (0.65f + (0.35f * pulse)) : (binding.IsOffline ? 0.45f : 0.95f);
      _brush.Color = ToColor4(toneCol, dotAlpha * dim);
      _d2dContext.FillEllipse(new Ellipse(new Vector2(x + dotR, y + (8.5f * uiScale)), dotR, dotR), _brush);

      float textX = x + (12f * uiScale);
      float textW = MathF.Max(40f, colW - (12f * uiScale));
      string nodeName = Truncate(binding.DisplayName, 12);
      DrawShadowedText(nodeName, _fleetNodeFont, textX, y, textW, 18f * uiScale, ToColor4(theme.HudPrimary, 0.96f * dim));

      if(binding.IsBottlenecked)
      {
         float nameW = MeasureTextWidth(nodeName, _fleetNodeFont);
         float badgeX = textX + MathF.Min(nameW + (6f * uiScale), textW * 0.56f);
         if(badgeX + (44f * uiScale) <= x + colW + (8f * uiScale))
         {
            DrawShadowedText("BOTTLENECK", _sectionHeaderFont, badgeX, y + (1f * uiScale), MathF.Max(40f, (x + colW) - badgeX + (6f * uiScale)), 16f * uiScale, ToColor4(theme.HudCrimson, (0.78f + (0.22f * pulse)) * dim));
         }
      }

      float line2Y = y + (19f * uiScale);
      float line3Y = y + (35f * uiScale);
      float barY = y + (52f * uiScale);
      float barH = MathF.Max(2.5f, 3.2f * uiScale);

      bool isStandby = string.Equals(binding.Tone, "standby", StringComparison.Ordinal);
      if(binding.IsOffline || isStandby || node is null)
      {
         string stateStr = binding.IsOffline ? "OFFLINE" : "NO TELEMETRY";
         DrawShadowedText(stateStr, _fleetMetricFont, x, line2Y, colW, 16f * uiScale, ToColor4(toneCol, 0.78f * dim));
         DrawMicroProgressBar(x, barY, colW * 0.92f, barH, 0f, toneCol, dim * 0.45f);
         return;
      }

      int cpuInt = (int)MathF.Round(Math.Clamp(node.CpuPercent, 0f, 100f));
      int? gpuInt = node.GpuPercent is float g ? (int)MathF.Round(Math.Clamp(g, 0f, 100f)) : null;
      string computeLine = gpuInt is int gv
         ? string.Format(CultureInfo.InvariantCulture, "CPU {0}% · GPU {1}%", cpuInt, gv)
         : string.Format(CultureInfo.InvariantCulture, "CPU {0}%", cpuInt);

      string ramPart = node.RamTotalGb > 0.5f
         ? string.Format(CultureInfo.InvariantCulture, "RAM {0:0}/{1:0}G", node.RamUsedGb, node.RamTotalGb)
         : string.Format(CultureInfo.InvariantCulture, "RAM {0:0}%", node.RamPercent);
      string memAgentLine = node.ActiveAgents > 0
         ? string.Format(CultureInfo.InvariantCulture, "{0} · {1} AGT", ramPart, node.ActiveAgents)
         : ramPart;

      DrawShadowedText(computeLine, _fleetMetricFont, x, line2Y, colW, 16f * uiScale, ToColor4(binding.IsBottlenecked ? theme.HudCrimson : theme.HudPrimary, 0.90f * dim));
      DrawShadowedText(memAgentLine, _fleetMetricFont, x, line3Y, colW, 16f * uiScale, ToColor4(theme.HudPrimary, 0.68f * dim));

      // Split micro progress bars: CPU (left half) + GPU/RAM (right half)
      float halfBarW = (colW * 0.92f - (5f * uiScale)) * 0.5f;
      RgbaColor cpuBarCol = cpuInt >= 85 ? theme.HudCrimson : theme.HudAccent;
      DrawMicroProgressBar(x, barY, halfBarW, barH, cpuInt / 100f, cpuBarCol, dim);

      float secondFrac = gpuInt is int gVal ? gVal / 100f : Math.Clamp(node.RamPercent / 100f, 0f, 1f);
      RgbaColor secondCol = (gpuInt ?? 0) >= 85 ? theme.HudCrimson : theme.HudSecondary;
      DrawMicroProgressBar(x + halfBarW + (5f * uiScale), barY, halfBarW, barH, secondFrac, secondCol, dim);
   }

   private void DrawMicroProgressBar(float x, float y, float width, float height, float fraction, RgbaColor fillCol, float dim)
   {
      _brush.Color = new Color4(0.18f, 0.26f, 0.36f, 0.36f * dim);
      _d2dContext.FillRectangle(new RawRectF(x, y, x + width, y + height), _brush);

      float fillW = Math.Clamp(fraction, 0f, 1f) * width;
      if(fillW > 0.5f)
      {
         _brush.Color = ToColor4(fillCol, 0.90f * dim);
         _d2dContext.FillRectangle(new RawRectF(x, y, x + fillW, y + height), _brush);
      }
   }

   private float DrawMissionAndAgentsBand(
      MetropolisThemeColors theme,
      VigiliaSnapshot? snapshot,
      float leftX,
      float startY,
      float overlayW,
      float uiScale,
      float elapsedSeconds,
      bool isNightWatch,
      bool redacted,
      float dim)
   {
      // Prominent crisp MISSION DIGEST headline (18 * uiScale Bold!) sized dynamically to overlay width
      int maxHeadlineChars = Math.Clamp((int)(overlayW / (11.2f * uiScale)) - 18, 38, 108);
      string missionTitle = FormatMissionDigest(snapshot, isNightWatch, redacted, maxHeadlineChars);
      float titleH = 26f * uiScale;
      DrawShadowedText(missionTitle, _missionTitleFont, leftX, startY, overlayW, titleH, ToColor4(theme.HudPrimary, 0.96f * dim));

      float subY = startY + titleH + (6f * uiScale);
      int totalAgents = ComputeActiveAgentCount(snapshot);
      string header = isNightWatch
         ? "NIGHT WATCH · LAST COMPLETED"
         : string.Format(CultureInfo.InvariantCulture, "ACTIVE AGENTS [{0}] · LIVE T3 WORK", totalAgents);

      float subH = 18f * uiScale;
      DrawShadowedText(header, _sectionHeaderFont, leftX, subY, overlayW, subH, ToColor4(theme.HudAccent, 0.88f * dim));
      _brush.Color = ToColor4(theme.HudAccent, 0.26f * dim);
      _d2dContext.DrawLine(new Vector2(leftX, subY + subH), new Vector2(leftX + (overlayW * 0.82f), subY + subH), _brush, 1.0f * uiScale);

      float y = subY + subH + (6f * uiScale);
      float rowStep = 21.5f * uiScale;

      if(isNightWatch)
      {
         IReadOnlyList<CompletedTask> completed = snapshot?.Mission.RecentCompleted ?? [];
         int rows = Math.Min(4, completed.Count);
         for(int i = 0; i < rows; i++)
         {
            CompletedTask item = completed[i];
            string proj = redacted ? "PROJ" : (string.IsNullOrWhiteSpace(item.Project) ? "OPS" : item.Project.ToUpperInvariant());
            string title = redacted ? "Completed task [redacted]" : Truncate(item.Title, 78);
            string line = string.Format(CultureInfo.InvariantCulture, "✓ [{0}]  {1}", proj, title);
            DrawShadowedText(line, _agentFont, leftX, y, overlayW, rowStep, ToColor4(theme.HudPrimary, 0.84f * dim));
            y += rowStep;
         }

         return rows > 0 ? y : DrawStandbyAgentRow(theme, leftX, y, overlayW, rowStep, dim);
      }

      IReadOnlyList<ThreadSummary> threads = snapshot?.Mission.ActiveThreads ?? [];
      int threadRows = Math.Min(4, threads.Count);
      if(threadRows == 0)
      {
         return DrawStandbyAgentRow(theme, leftX, y, overlayW, rowStep, dim);
      }

      float pulse = 0.55f + (0.45f * MathF.Sin(elapsedSeconds * 5.0f));
      for(int i = 0; i < threadRows; i++)
      {
         DrawActiveThreadRow(theme, threads[i], leftX, y, overlayW, rowStep, uiScale, pulse, redacted, dim);
         y += rowStep;
      }

      return y;
   }

   private void DrawActiveThreadRow(
      MetropolisThemeColors theme,
      ThreadSummary thread,
      float leftX,
      float y,
      float overlayW,
      float rowH,
      float uiScale,
      float pulse,
      bool redacted,
      float dim)
   {
      bool isRunning = string.Equals(thread.Status, "running", StringComparison.OrdinalIgnoreCase);
      RgbaColor dotColor = isRunning ? theme.HudSecondary : theme.HudAccent;
      float dotR = 3.5f * uiScale;
      _brush.Color = ToColor4(dotColor, (isRunning ? (0.48f + (0.52f * pulse)) : 0.65f) * dim);
      _d2dContext.FillEllipse(new Ellipse(new Vector2(leftX + (5f * uiScale), y + (9.5f * uiScale)), dotR, dotR), _brush);

      string proj = redacted ? "PROJECT" : (string.IsNullOrWhiteSpace(thread.Project) ? "FLEET" : thread.Project);
      string branch = redacted || string.IsNullOrWhiteSpace(thread.Branch) ? string.Empty : string.Concat(" (", thread.Branch, ")");
      string prefix = string.Format(CultureInfo.InvariantCulture, "[{0}{1}]  ", proj, branch);
      string title = redacted ? "Autonomous agent workstream" : Truncate(thread.Title, 64);
      string sub = thread.ActiveSubagents > 0
         ? string.Format(CultureInfo.InvariantCulture, " · {0} sub", thread.ActiveSubagents)
         : string.Empty;
      string modelTag = string.IsNullOrWhiteSpace(thread.Model)
         ? (string.IsNullOrWhiteSpace(thread.Provider) ? "agent" : thread.Provider)
         : string.Format(CultureInfo.InvariantCulture, "{0}/{1}", thread.Provider, thread.Model);
      string tail = string.Format(CultureInfo.InvariantCulture, "  ·  {0}{1}", modelTag, sub);

      float x = leftX + (15f * uiScale);
      float availW = overlayW - (15f * uiScale);
      float prefixW = MeasureTextWidth(prefix, _agentFont);
      float titleW = MeasureTextWidth(title, _agentFont);

      DrawShadowedText(prefix, _agentFont, x, y, prefixW + (8f * uiScale), rowH, ToColor4(theme.HudAccent, 0.94f * dim));
      DrawShadowedText(title, _agentFont, x + prefixW, y, MathF.Max(80f, availW - prefixW), rowH, ToColor4(theme.HudPrimary, 0.94f * dim));
      if(prefixW + titleW + (20f * uiScale) < availW)
      {
         DrawShadowedText(tail, _agentFont, x + prefixW + titleW, y, availW - prefixW - titleW, rowH, ToColor4(theme.HudSecondary, 0.78f * dim));
      }
   }

   private float DrawStandbyAgentRow(MetropolisThemeColors theme, float leftX, float y, float overlayW, float rowStep, float dim)
   {
      DrawShadowedText("[STANDBY]  Awaiting live vigilia-daemon SSE stream", _agentFont, leftX, y, overlayW, rowStep, ToColor4(theme.HudPrimary, 0.68f * dim));
      return y + rowStep;
   }

   private void DrawLiveOpsStreamBand(
      MetropolisThemeColors theme,
      IReadOnlyList<OpsEvent> ops,
      float leftX,
      float startY,
      float overlayW,
      float availableH,
      float uiScale,
      float elapsedSeconds,
      bool redacted,
      float dim)
   {
      float headerH = 18f * uiScale;
      DrawShadowedText("LIVE OPS · CODE, TOOL & TELEMETRY STREAM", _sectionHeaderFont, leftX, startY, overlayW, headerH, ToColor4(theme.HudPrimary, 0.74f * dim));
      _brush.Color = ToColor4(theme.HudPrimary, 0.22f * dim);
      _d2dContext.DrawLine(new Vector2(leftX, startY + headerH), new Vector2(leftX + (overlayW * 0.96f), startY + headerH), _brush, 1.0f * uiScale);

      float y = startY + headerH + (6f * uiScale);
      float rowStep = 19.5f * uiScale;
      int maxFitRows = Math.Clamp((int)MathF.Floor((availableH - headerH - (6f * uiScale)) / rowStep), 8, 20);
      float pulse = 0.50f + (0.50f * MathF.Sin(elapsedSeconds * 5.2f));

      if(ops.Count == 0)
      {
         DrawFallbackOpsRows(theme, leftX, y, overlayW, rowStep, uiScale, dim);
         return;
      }

      int count = Math.Min(maxFitRows, ops.Count);
      for(int i = 0; i < count; i++)
      {
         OpsEvent ev = ops[i];
         float fadeT = count > 1 ? (float)i / (count - 1) : 0f;
         float rowAlpha = Math.Clamp(0.96f - (fadeT * 0.44f), 0.48f, 0.96f) * dim;
         DrawOpsStreamRow(theme, ev, leftX, y, overlayW, rowStep, uiScale, pulse, rowAlpha, redacted);
         y += rowStep;
      }
   }

   private void DrawOpsStreamRow(
      MetropolisThemeColors theme,
      OpsEvent ev,
      float leftX,
      float y,
      float overlayW,
      float rowH,
      float uiScale,
      float pulse,
      float alpha,
      bool redacted)
   {
      bool isRunning = string.Equals(ev.Status, "running", StringComparison.OrdinalIgnoreCase);
      string timeText = FormatOpsTimestamp(ev.Timestamp);
      string verb = NormalizeOpsVerb(ev.Verb);
      string project = redacted ? "PROJ" : Truncate(string.IsNullOrWhiteSpace(ev.Project) ? "SYS" : ev.Project, 11);
      RgbaColor verbColor = ResolveVerbColor(verb, ev.Status, theme);

      if(isRunning)
      {
         float dotR = 3.1f * uiScale;
         _brush.Color = ToColor4(verbColor, Math.Clamp(alpha * (0.55f + (0.45f * pulse)), 0.25f, 1.0f));
         _d2dContext.FillEllipse(new Ellipse(new Vector2(leftX + (4.5f * uiScale), y + (8.8f * uiScale)), dotR, dotR), _brush);
      }

      float colTime = leftX + (14f * uiScale);
      float colVerb = colTime + (76f * uiScale);
      float colProj = colVerb + (58f * uiScale);
      float colSummary = colProj + (108f * uiScale);
      float summaryW = MathF.Max(120f, overlayW - (colSummary - leftX));
      int maxSummaryChars = Math.Clamp((int)(summaryW / (8.0f * uiScale)), 36, 112);
      string summary = redacted ? "[redacted]" : Truncate(ev.Summary, maxSummaryChars);

      DrawShadowedText(timeText, _streamFont, colTime, y, 74f * uiScale, rowH, ToColor4(theme.HudPrimary, alpha * 0.62f));
      DrawShadowedText(verb, _streamFont, colVerb, y, 56f * uiScale, rowH, ToColor4(verbColor, Math.Clamp(alpha * 1.06f, 0.30f, 1.0f)));
      DrawShadowedText(string.Concat("[", project, "]"), _streamFont, colProj, y, 104f * uiScale, rowH, ToColor4(theme.HudAccent, alpha * 0.84f));
      DrawShadowedText(summary, _streamFont, colSummary, y, summaryW, rowH, ToColor4(theme.HudPrimary, alpha * 0.94f));
   }

   private void DrawFallbackOpsRows(MetropolisThemeColors theme, float leftX, float startY, float overlayW, float rowStep, float uiScale, float dim)
   {
      float y = startY;
      float colTime = leftX + (14f * uiScale);
      float colVerb = colTime + (76f * uiScale);
      float colProj = colVerb + (58f * uiScale);
      float colSummary = colProj + (108f * uiScale);

      for(int i = 0; i < s_fallbackOpsRows.Length; i++)
      {
         (string verb, string project, string summary) = s_fallbackOpsRows[i];
         float alpha = (0.90f - (i * 0.08f)) * dim;
         RgbaColor verbCol = ResolveVerbColor(verb, "ok", theme);
         DrawShadowedText("--:--:--", _streamFont, colTime, y, 74f * uiScale, rowStep, ToColor4(theme.HudPrimary, alpha * 0.58f));
         DrawShadowedText(verb, _streamFont, colVerb, y, 56f * uiScale, rowStep, ToColor4(verbCol, alpha));
         DrawShadowedText(string.Concat("[", project, "]"), _streamFont, colProj, y, 104f * uiScale, rowStep, ToColor4(theme.HudAccent, alpha * 0.80f));
         DrawShadowedText(summary, _streamFont, colSummary, y, MathF.Max(120f, overlayW - (colSummary - leftX)), rowStep, ToColor4(theme.HudPrimary, alpha * 0.88f));
         y += rowStep;
      }
   }

   private void DrawHeroSpireCallouts(
      Matrix4x4 vp,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> bindings,
      RawRectF overlayExclusion,
      float uiScale,
      float driftX,
      float driftY,
      float dim)
   {
      float padX = 24f * uiScale;
      float padY = 20f * uiScale;
      float labelH = 20f * uiScale;
      var placedRects = new List<RawRectF>(bindings.Count);

      foreach(MetropolisHeroBinding binding in bindings)
      {
         MetropolisHeroSlot slot = binding.Slot;
         ProjectedPoint? pTip = MetropolisCamera.ProjectToScreen(new Vector3(slot.Position.X, slot.SpireTop + 1.5f, slot.Position.Z), vp, _width, _height);
         ProjectedPoint? pLbl = MetropolisCamera.ProjectToScreen(new Vector3(slot.Position.X, slot.SpireTop + 8.5f, slot.Position.Z), vp, _width, _height);
         if(pTip is null || pLbl is null)
         {
            continue;
         }

         if(pLbl.Value.X < padX || pLbl.Value.X > _width - padX || pTip.Value.Y < -20f || pLbl.Value.Y > _height - (48f * uiScale))
         {
            continue;
         }

         string name = binding.DisplayName;
         string suffix = string.Concat(" · ", binding.MetricsLine);
         float nameW = MeasureTextWidth(name, _labelBoldFont);
         float fullW = MeasureTextWidth(string.Concat(name, suffix), _labelBoldFont);

         float lx = MathF.Round(Math.Clamp(pLbl.Value.X + driftX, padX, MathF.Max(padX, _width - padX)));
         float ly = MathF.Round(Math.Clamp(pLbl.Value.Y + driftY, padY + labelH, MathF.Max(padY + labelH, _height - (52f * uiScale))));
         float startX = Math.Clamp(lx - (fullW * 0.5f), padX, MathF.Max(padX, _width - fullW - padX));
         float textY = MathF.Max(padY, ly - labelH - (2f * uiScale));

         var labelRect = new RawRectF(startX - (6f * uiScale), textY - (4f * uiScale), startX + fullW + (10f * uiScale), ly + (10f * uiScale));

         if(RectsIntersect(labelRect, overlayExclusion) || HasRectCollision(labelRect, placedRects))
         {
            continue;
         }

         placedRects.Add(labelRect);
         DrawSingleSpireCallout(theme, binding, name, suffix, nameW, fullW, startX, textY, labelH, lx, ly, MathF.Round(pTip.Value.X + driftX), MathF.Round(pTip.Value.Y + driftY), uiScale, dim);
      }
   }

   private static bool HasRectCollision(RawRectF candidate, List<RawRectF> existingRects)
   {
      foreach(RawRectF existing in existingRects)
      {
         if(RectsIntersect(candidate, existing))
         {
            return true;
         }
      }

      return false;
   }

   private void DrawSingleSpireCallout(
      MetropolisThemeColors theme,
      MetropolisHeroBinding binding,
      string name,
      string suffix,
      float nameW,
      float fullW,
      float startX,
      float textY,
      float labelH,
      float lx,
      float ly,
      float tx,
      float ty,
      float uiScale,
      float dim)
   {
      RgbaColor toneCol = ResolveToneColor(binding.Tone, theme);
      RgbaColor lineCol = binding.IsBottlenecked
         ? new RgbaColor(1f, 0.30f, 0.21f, 0.60f)
         : binding.IsOffline
            ? new RgbaColor(1f, 0.32f, 0.26f, 0.45f)
            : theme.HudLine;

      _brush.Color = ToColor4(lineCol, lineCol.A * dim);
      float lineStartY = MathF.Max(ly + (6f * uiScale), MathF.Min(ty, ly + (44f * uiScale)));
      _d2dContext.DrawLine(new Vector2(tx, lineStartY), new Vector2(lx, ly + (5f * uiScale)), _brush, 1.1f * uiScale);

      float dHalf = 3.0f * uiScale;
      _brush.Color = ToColor4(toneCol, dim);
      _d2dContext.Transform = Matrix3x2.CreateRotation(MathF.PI * 0.25f, new Vector2(lx, ly + (4.5f * uiScale)));
      _d2dContext.FillRectangle(new RawRectF(lx - dHalf, ly + (4.5f * uiScale) - dHalf, lx + dHalf, ly + (4.5f * uiScale) + dHalf), _brush);
      _d2dContext.Transform = Matrix3x2.Identity;

      _brush.Color = new Color4(0.008f, 0.015f, 0.03f, 0.92f);
      _d2dContext.DrawText(string.Concat(name, suffix), _labelBoldFont, new RawRectF(startX + 1.2f, textY + 1.2f, startX + fullW + (16f * uiScale), textY + labelH + 2f), _brush);

      _brush.Color = ToColor4(theme.HudPrimary, dim);
      _d2dContext.DrawText(name, _labelBoldFont, new RawRectF(startX, textY, startX + nameW + (10f * uiScale), textY + labelH), _brush);

      _brush.Color = ToColor4(toneCol, dim);
      _d2dContext.DrawText(suffix, _labelBoldFont, new RawRectF(startX + nameW, textY, startX + fullW + (16f * uiScale), textY + labelH), _brush);
   }

   private void DrawDevHotkeyHint(MetropolisThemeColors theme, MetropolisCameraMode cameraMode, string paletteName, float uiScale, float elapsedSeconds, float dim)
   {
      string hdrTag = _isHdrActive ? " · HDR" : string.Empty;
      string hint = string.Format(
         CultureInfo.InvariantCulture,
         "[{0}{1}] {2} | 1/2/3 CAM · T THEME · S SURGE · N NIGHT · R REDACT · ESC",
         cameraMode,
         hdrTag,
         paletteName.ToUpperInvariant());
      float margin = 24f * uiScale;
      float hintH = 18f * uiScale;
      float swayX = MathF.Sin(elapsedSeconds * 0.045f) * 32f * uiScale;
      float swayY = MathF.Cos(elapsedSeconds * 0.035f) * 4f * uiScale;
      float hintY = _height - margin - hintH + (6f * uiScale) + swayY;
      float leftEdge = (_width * 0.54f) + swayX;
      float rightEdge = MathF.Min(_width - margin, _width - margin + swayX);
      _brush.Color = new Color4(0.004f, 0.008f, 0.016f, 0.78f);
      _d2dContext.DrawText(hint, _hotkeyFont, new RawRectF(leftEdge + 1f, hintY + 1f, rightEdge + 1f, hintY + hintH + 1f), _brush);
      _brush.Color = ToColor4(theme.HudPrimary, 0.48f * dim);
      _d2dContext.DrawText(hint, _hotkeyFont, new RawRectF(leftEdge, hintY, rightEdge, hintY + hintH), _brush);
   }

   private void DrawDaemonReconnectingBanner(MetropolisThemeColors theme, float uiScale, float driftX, float driftY, float dim)
   {
      const string Banner = "DAEMON LINK LOST — RECONNECTING";
      float top = (24f * uiScale) + driftY;
      float bannerH = 30f * uiScale;
      _brush.Color = new Color4(0.01f, 0.02f, 0.04f, 0.90f);
      _d2dContext.DrawText(Banner, _bannerFont, new RawRectF(1.2f + driftX, top + 1.2f, _width + driftX, top + bannerH), _brush);

      _brush.Color = ToColor4(theme.HudAmber, 0.92f * dim);
      _d2dContext.DrawText(Banner, _bannerFont, new RawRectF(driftX, top, _width + driftX, top + bannerH), _brush);
   }

   private void DrawShadowedText(string text, IDWriteTextFormat format, float x, float y, float w, float h, Color4 color)
   {
      _brush.Color = new Color4(0.006f, 0.012f, 0.024f, Math.Clamp(color.A * 0.95f, 0f, 0.94f));
      _d2dContext.DrawText(text, format, new RawRectF(x + 1.2f, y + 1.2f, x + w + 1.2f, y + h + 1.2f), _brush);
      _brush.Color = color;
      _d2dContext.DrawText(text, format, new RawRectF(x, y, x + w, y + h), _brush);
   }

   private static NodeTelemetry? ResolveNodeTelemetry(VigiliaSnapshot? snapshot, int slotIndex)
   {
      if(snapshot is null)
      {
         return null;
      }

      if(slotIndex == 0)
      {
         return snapshot.LocalNode;
      }

      int peerIndex = slotIndex - 1;
      return peerIndex >= 0 && peerIndex < snapshot.Peers.Count ? snapshot.Peers[peerIndex] : null;
   }

   private static bool RectsIntersect(RawRectF a, RawRectF b)
   {
      return a.Left < b.Right && a.Right > b.Left && a.Top < b.Bottom && a.Bottom > b.Top;
   }

   private static int ComputeActiveAgentCount(VigiliaSnapshot? snapshot)
   {
      if(snapshot is null)
      {
         return 0;
      }

      int sum = snapshot.LocalNode.ActiveAgents;
      foreach(NodeTelemetry peer in snapshot.Peers)
      {
         sum += peer.ActiveAgents;
      }

      return Math.Max(sum, snapshot.Mission.ActiveThreads.Count);
   }

   private static string FormatOpsTimestamp(string timestamp)
   {
      if(DateTimeOffset.TryParse(timestamp, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out DateTimeOffset dto))
      {
         return dto.ToLocalTime().ToString("HH:mm:ss", CultureInfo.InvariantCulture);
      }

      return "--:--:--";
   }

   private static string NormalizeOpsVerb(string verb)
   {
      if(string.IsNullOrWhiteSpace(verb))
      {
         return "OPS";
      }

      string upper = verb.Trim().ToUpperInvariant();
      return string.Equals(upper, "CHECKPOINT", StringComparison.Ordinal) ? "CHKPT" : Truncate(upper, 5);
   }

   private static RgbaColor ResolveVerbColor(string verb, string status, MetropolisThemeColors theme)
   {
      if(string.Equals(status, "error", StringComparison.OrdinalIgnoreCase)
         || string.Equals(verb, "ERR", StringComparison.Ordinal))
      {
         return theme.HudCrimson;
      }

      return verb switch
      {
         "EXEC" => theme.HudAccent,
         "EDIT" => theme.HudSecondary,
         "AGENT" => new RgbaColor(0.62f, 0.90f, 1.0f, 1.0f),
         "TOOL" => new RgbaColor(0.42f, 0.76f, 0.98f, 1.0f),
         "CHKPT" => new RgbaColor(0.24f, 0.90f, 0.78f, 1.0f),
         "WARN" => theme.HudAmber,
         _ => theme.HudPrimary,
      };
   }

   private static string Truncate(string value, int maxLen)
   {
      if(string.IsNullOrEmpty(value) || value.Length <= maxLen)
      {
         return value;
      }

      return string.Concat(value.AsSpan(0, Math.Max(1, maxLen - 1)), "…");
   }

   private static string FormatMissionDigest(VigiliaSnapshot? snapshot, bool isNightWatch, bool redacted, int maxHeadlineChars)
   {
      if(redacted)
      {
         return isNightWatch
            ? "MISSION DIGEST // NIGHT WATCH · STANDING BY [REDACTED]"
            : "MISSION DIGEST // LIVE 3D MAINFRAME METROPOLIS [REDACTED]";
      }

      if(snapshot is null)
      {
         return "MISSION DIGEST // GRAND MAINFRAME METROPOLIS · STANDBY";
      }

      if(isNightWatch)
      {
         if(snapshot.Mission.RecentCompleted.Count > 0)
         {
            CompletedTask last = snapshot.Mission.RecentCompleted[0];
            return string.Format(
               CultureInfo.InvariantCulture,
               "MISSION DIGEST // NIGHT WATCH · LAST: {0}",
               Truncate(last.Title, Math.Max(28, maxHeadlineChars - 18)));
         }

         return "MISSION DIGEST // NIGHT WATCH · FLEET QUIET";
      }

      string headline = string.IsNullOrWhiteSpace(snapshot.Mission.Headline)
         ? "Fleet telemetry active"
         : Truncate(snapshot.Mission.Headline, maxHeadlineChars);
      return string.Concat("MISSION DIGEST // ", headline);
   }

   private float MeasureTextWidth(string text, IDWriteTextFormat format)
   {
      using IDWriteTextLayout layout = _dwriteFactory.CreateTextLayout(text, format, 2400f, 64f);
      return layout.Metrics.WidthIncludingTrailingWhitespace;
   }

   private IDWriteTextFormat CreateTextFormat(string fontFamilyName, float size, DWriteFontWeight weight)
   {
      return _dwriteFactory.CreateTextFormat(
         fontFamilyName,
         null,
         weight,
         DWriteFontStyle.Normal,
         DWriteFontStretch.Normal,
         size,
         "en-us");
   }

   private static RgbaColor ResolveToneColor(string tone, MetropolisThemeColors theme)
   {
      return tone switch
      {
         "crimson" => theme.HudCrimson,
         "secondary" => theme.HudSecondary,
         "amber" => theme.HudAmber,
         "standby" => new RgbaColor(0.56f, 0.72f, 0.88f, 0.88f),
         "offline" => new RgbaColor(1f, 0.34f, 0.28f, 0.88f),
         _ => theme.HudAccent,
      };
   }

   private static Vector3 ResolveMistTint(string tint, MetropolisThemeColors theme)
   {
      return tint switch
      {
         "crimson" => new Vector3(theme.Crimson.X * 0.52f, theme.Crimson.Y * 0.30f, theme.Crimson.Z * 0.20f),
         "bright" => new Vector3(theme.Bright.X * 0.32f, theme.Bright.Y * 0.40f, theme.Bright.Z * 0.48f),
         "primary" => new Vector3(theme.Primary.X * 0.28f, theme.Primary.Y * 0.33f, theme.Primary.Z * 0.40f),
         "secondary" => new Vector3(theme.Secondary.X * 0.22f, theme.Secondary.Y * 0.36f, theme.Secondary.Z * 0.30f),
         _ => new Vector3(theme.SkyHorizon.X * 1.12f, theme.SkyHorizon.Y * 1.22f, theme.SkyHorizon.Z * 1.32f),
      };
   }

   private Color4 ToColor4(RgbaColor c, float alphaOverride)
   {
      float a = Math.Clamp(alphaOverride, 0f, 1f);
      if(!_isHdrActive)
      {
         return new Color4(c.R, c.G, c.B, a);
      }

      // Linear scRGB conversion calibrated around ~140 nits (1.75x 80-nit reference) for crisp, burn-in-safe HDR HUD text
      const float HdrHudScale = 1.75f;
      return new Color4(
         MathF.Pow(Math.Clamp(c.R, 0f, 1f), 2.2f) * HdrHudScale,
         MathF.Pow(Math.Clamp(c.G, 0f, 1f), 2.2f) * HdrHudScale,
         MathF.Pow(Math.Clamp(c.B, 0f, 1f), 2.2f) * HdrHudScale,
         a);
   }

   private static float GetLoad(IReadOnlyList<MetropolisHeroBinding> bindings, int idx)
   {
      return idx < bindings.Count ? bindings[idx].LoadFactor : 0f;
   }

   private static float GetHot(IReadOnlyList<MetropolisHeroBinding> bindings, int idx)
   {
      return idx < bindings.Count && bindings[idx].IsBottlenecked ? 1f : 0f;
   }

   private static uint ProbeMsaaSampleCount(ID3D11Device device)
   {
      uint colorQuality = device.CheckMultisampleQualityLevels(Format.R16G16B16A16_Float, 4);
      uint depthQuality = device.CheckMultisampleQualityLevels(Format.D24_UNorm_S8_UInt, 4);
      return colorQuality > 0 && depthQuality > 0 ? 4u : 1u;
   }

   private void CreateSizeDependentResources()
   {
      using ID3D11Texture2D backBuffer = _swapChain.GetBuffer<ID3D11Texture2D>(0);
      _backBufferRtv = _device.CreateRenderTargetView(backBuffer);

      using IDXGISurface dxgiSurface = backBuffer.QueryInterface<IDXGISurface>();
      var bitmapProps = new BitmapProperties1(
         new D2D1PixelFormat(_swapChainFormat, D2D1AlphaMode.Premultiplied),
         96f,
         96f,
         BitmapOptions.Target | BitmapOptions.CannotDraw);
      _d2dTargetBitmap = _d2dContext.CreateBitmapFromDxgiSurface(dxgiSurface, bitmapProps);
      _d2dContext.Target = _d2dTargetBitmap;

      _hdrTarget = CreateRenderTarget(_width, _height, withDepth: true, sampleCount: _hdrMsaaSampleCount);
      _reflTarget = CreateRenderTarget(Math.Max(16, _width / 2), Math.Max(16, _height / 2), withDepth: true, sampleCount: 1u);
      _bloomTightA = CreateRenderTarget(Math.Max(16, _width / 4), Math.Max(16, _height / 4), withDepth: false, sampleCount: 1u);
      _bloomTightB = CreateRenderTarget(Math.Max(16, _width / 4), Math.Max(16, _height / 4), withDepth: false, sampleCount: 1u);
      _bloomWideA = CreateRenderTarget(Math.Max(16, _width / 8), Math.Max(16, _height / 8), withDepth: false, sampleCount: 1u);
      _bloomWideB = CreateRenderTarget(Math.Max(16, _width / 8), Math.Max(16, _height / 8), withDepth: false, sampleCount: 1u);
   }

   private void DisposeSizeDependentResources()
   {
      _d2dContext.Target = null;
      _d2dTargetBitmap?.Dispose();
      _d2dTargetBitmap = null;

      _backBufferRtv?.Dispose();
      _backBufferRtv = null;

      _hdrTarget?.Dispose();
      _hdrTarget = null;
      _reflTarget?.Dispose();
      _reflTarget = null;
      _bloomTightA?.Dispose();
      _bloomTightA = null;
      _bloomTightB?.Dispose();
      _bloomTightB = null;
      _bloomWideA?.Dispose();
      _bloomWideA = null;
      _bloomWideB?.Dispose();
      _bloomWideB = null;
   }

   private RenderTargetBundle CreateRenderTarget(int width, int height, bool withDepth, uint sampleCount)
   {
      bool isMsaa = sampleCount > 1;
      var colorDesc = new Texture2DDescription
      {
         Width = (uint)width,
         Height = (uint)height,
         MipLevels = 1,
         ArraySize = 1,
         Format = Format.R16G16B16A16_Float,
         SampleDescription = new SampleDescription(sampleCount, 0),
         Usage = ResourceUsage.Default,
         BindFlags = isMsaa ? BindFlags.RenderTarget : (BindFlags.RenderTarget | BindFlags.ShaderResource),
      };
      ID3D11Texture2D colorTex = _device.CreateTexture2D(colorDesc);
      ID3D11RenderTargetView rtv = _device.CreateRenderTargetView(colorTex);

      ID3D11Texture2D? resolveTex = null;
      ID3D11ShaderResourceView srv;
      if(isMsaa)
      {
         var resolveDesc = new Texture2DDescription
         {
            Width = (uint)width,
            Height = (uint)height,
            MipLevels = 1,
            ArraySize = 1,
            Format = Format.R16G16B16A16_Float,
            SampleDescription = new SampleDescription(1, 0),
            Usage = ResourceUsage.Default,
            BindFlags = BindFlags.ShaderResource,
         };
         resolveTex = _device.CreateTexture2D(resolveDesc);
         srv = _device.CreateShaderResourceView(resolveTex);
      }
      else
      {
         srv = _device.CreateShaderResourceView(colorTex);
      }

      ID3D11Texture2D? depthTex = null;
      ID3D11DepthStencilView? dsv = null;
      if(withDepth)
      {
         var depthDesc = new Texture2DDescription
         {
            Width = (uint)width,
            Height = (uint)height,
            MipLevels = 1,
            ArraySize = 1,
            Format = Format.D24_UNorm_S8_UInt,
            SampleDescription = new SampleDescription(sampleCount, 0),
            Usage = ResourceUsage.Default,
            BindFlags = BindFlags.DepthStencil,
         };
         depthTex = _device.CreateTexture2D(depthDesc);
         dsv = _device.CreateDepthStencilView(depthTex);
      }

      return new RenderTargetBundle(width, height, colorTex, resolveTex, rtv, srv, depthTex, dsv);
   }

   private ID3D11Buffer CreateConstantBuffer<T>()
      where T : unmanaged
   {
      int rawSize = Marshal.SizeOf<T>();
      int alignedSize = (rawSize + 15) & ~15;
      return _device.CreateBuffer(new BufferDescription((uint)alignedSize, BindFlags.ConstantBuffer, ResourceUsage.Default));
   }

   private static (ID3D11Device Device, ID3D11DeviceContext Context) CreateD3D11Device()
   {
      D3D11FeatureLevel[] levels = [D3D11FeatureLevel.Level_11_1, D3D11FeatureLevel.Level_11_0];
      const DeviceCreationFlags Flags = DeviceCreationFlags.BgraSupport;

      Result hw = D3D11.D3D11CreateDevice(null, DriverType.Hardware, Flags, levels, out ID3D11Device? hwDevice, out _, out ID3D11DeviceContext? hwContext);
      if(hw.Success && hwDevice is not null && hwContext is not null)
      {
         return (hwDevice, hwContext);
      }

      hwDevice?.Dispose();
      hwContext?.Dispose();

      Result warp = D3D11.D3D11CreateDevice(null, DriverType.Warp, Flags, levels, out ID3D11Device? warpDevice, out _, out ID3D11DeviceContext? warpContext);
      if(warp.Success && warpDevice is not null && warpContext is not null)
      {
         return (warpDevice, warpContext);
      }

      warpDevice?.Dispose();
      warpContext?.Dispose();
      throw new InvalidOperationException($"Failed to initialize D3D11 hardware or WARP device (HW={hw}, WARP={warp}).");
   }

   private static bool DetectHdrDisplay(IDXGIAdapter adapter)
   {
      uint outputIndex = 0;
      while(adapter.EnumOutputs(outputIndex, out IDXGIOutput? output).Success && output is not null)
      {
         using(output)
         {
            using IDXGIOutput6? output6 = output.QueryInterfaceOrNull<IDXGIOutput6>();
            if(output6 is not null && output6.Description1.ColorSpace == ColorSpaceType.RgbFullG2084NoneP2020)
            {
               return true;
            }
         }

         outputIndex++;
      }

      return false;
   }

   private static bool TryApplyScRgbColorSpace(IDXGISwapChain1 swapChain)
   {
      using IDXGISwapChain3? sc3 = swapChain.QueryInterfaceOrNull<IDXGISwapChain3>();
      if(sc3 is null)
      {
         return false;
      }

      SwapChainColorSpaceSupportFlags support = sc3.CheckColorSpaceSupport(ColorSpaceType.RgbFullG10NoneP709);
      if((support & SwapChainColorSpaceSupportFlags.Present) == SwapChainColorSpaceSupportFlags.None)
      {
         return false;
      }

      try
      {
         sc3.SetColorSpace1(ColorSpaceType.RgbFullG10NoneP709);
         return true;
      }
      catch(SharpGenException)
      {
         return false;
      }
   }

   private static IDXGISwapChain1? TryCreateHdrSwapChain(
      IDXGIFactory2 factory,
      ID3D11Device device,
      nint hwnd,
      int width,
      int height)
   {
      var hdrDesc = new SwapChainDescription1
      {
         Width = (uint)width,
         Height = (uint)height,
         Format = Format.R16G16B16A16_Float,
         Stereo = false,
         SampleDescription = new SampleDescription(1, 0),
         BufferUsage = Usage.RenderTargetOutput,
         BufferCount = 2,
         Scaling = Scaling.Stretch,
         SwapEffect = SwapEffect.FlipDiscard,
         AlphaMode = Vortice.DXGI.AlphaMode.Ignore,
         Flags = SwapChainFlags.None,
      };

      try
      {
         IDXGISwapChain1 hdrSwapChain = factory.CreateSwapChainForHwnd(device, hwnd, hdrDesc);
         if(TryApplyScRgbColorSpace(hdrSwapChain))
         {
            return hdrSwapChain;
         }

         hdrSwapChain.Dispose();
      }
      catch(SharpGenException)
      {
         // Fall through cleanly to SDR swap chain
      }

      return null;
   }

   private static (IDXGISwapChain1 SwapChain, Format Format, bool IsHdr) CreateSwapChain(
      IDXGIFactory2 factory,
      ID3D11Device device,
      nint hwnd,
      int width,
      int height,
      bool preferHdr)
   {
      if(preferHdr)
      {
         IDXGISwapChain1? hdr = TryCreateHdrSwapChain(factory, device, hwnd, width, height);
         if(hdr is not null)
         {
            return (hdr, Format.R16G16B16A16_Float, true);
         }
      }

      var desc = new SwapChainDescription1
      {
         Width = (uint)width,
         Height = (uint)height,
         Format = Format.B8G8R8A8_UNorm,
         Stereo = false,
         SampleDescription = new SampleDescription(1, 0),
         BufferUsage = Usage.RenderTargetOutput,
         BufferCount = 2,
         Scaling = Scaling.Stretch,
         SwapEffect = SwapEffect.FlipDiscard,
         AlphaMode = Vortice.DXGI.AlphaMode.Ignore,
         Flags = SwapChainFlags.None,
      };

      try
      {
         return (factory.CreateSwapChainForHwnd(device, hwnd, desc), Format.B8G8R8A8_UNorm, false);
      }
      catch(SharpGenException)
      {
         desc.SwapEffect = SwapEffect.Discard;
         desc.BufferCount = 1;
         return (factory.CreateSwapChainForHwnd(device, hwnd, desc), Format.B8G8R8A8_UNorm, false);
      }
   }

   public void Dispose()
   {
      if(_disposed)
      {
         return;
      }

      _disposed = true;
      DisposeSizeDependentResources();
      DisposeBuffersAndStates();
      DisposeShadersAndDirect2D();

      _swapChain.Dispose();
      _context.Dispose();
      _device.Dispose();
   }

   private void DisposeBuffersAndStates()
   {
      _heroTowersVb?.Dispose();
      _heroTowersIb?.Dispose();
      _ribbonVb?.Dispose();
      _ribbonIb?.Dispose();
      _floorVb.Dispose();
      _fxQuadVb.Dispose();
      _packetQuadVb.Dispose();
      _packetInstanceVb.Dispose();

      _skyCb.Dispose();
      _buildingCb.Dispose();
      _floorCb.Dispose();
      _highwayCb.Dispose();
      _packetCb.Dispose();
      _fxCb.Dispose();
      _blurCb.Dispose();
      _compositeCb.Dispose();

      _rasterCullBack.Dispose();
      _rasterCullFront.Dispose();
      _rasterCullNone.Dispose();
      _depthDisabled.Dispose();
      _depthReadWrite.Dispose();
      _depthReadOnly.Dispose();
      _blendOpaque.Dispose();
      _blendAdditive.Dispose();
      _linearClampSampler.Dispose();
   }

   private void DisposeShadersAndDirect2D()
   {
      _fullscreenVs.Dispose();
      _skyPs.Dispose();
      _buildingVs.Dispose();
      _buildingPs.Dispose();
      _buildingLayout.Dispose();
      _floorVs.Dispose();
      _floorPs.Dispose();
      _floorLayout.Dispose();
      _highwayVs.Dispose();
      _highwayPs.Dispose();
      _highwayLayout.Dispose();
      _packetVs.Dispose();
      _packetPs.Dispose();
      _packetLayout.Dispose();
      _fxVs.Dispose();
      _fxPs.Dispose();
      _fxLayout.Dispose();
      _brightPassPs.Dispose();
      _blurPs.Dispose();
      _compositePs.Dispose();

      _brush.Dispose();
      DisposeScaledFonts();
      _dwriteFactory.Dispose();
      _d2dContext.Dispose();
      _d2dDevice.Dispose();
      _d2dFactory.Dispose();
   }

   private sealed class RenderTargetBundle(
      int width,
      int height,
      ID3D11Texture2D colorTexture,
      ID3D11Texture2D? resolveTexture,
      ID3D11RenderTargetView rtv,
      ID3D11ShaderResourceView srv,
      ID3D11Texture2D? depthTexture,
      ID3D11DepthStencilView? dsv) : IDisposable
   {
      public int Width { get; } = width;

      public int Height { get; } = height;

      public ID3D11RenderTargetView Rtv { get; } = rtv;

      public ID3D11ShaderResourceView Srv { get; } = srv;

      public ID3D11DepthStencilView? Dsv { get; } = dsv;

      public void ResolveIfNeeded(ID3D11DeviceContext context)
      {
         if(resolveTexture is not null)
         {
            context.ResolveSubresource(resolveTexture, 0, colorTexture, 0, Format.R16G16B16A16_Float);
         }
      }

      public void Dispose()
      {
         Dsv?.Dispose();
         depthTexture?.Dispose();
         Srv.Dispose();
         resolveTexture?.Dispose();
         Rtv.Dispose();
         colorTexture.Dispose();
      }
   }

   [StructLayout(LayoutKind.Sequential)]
   private readonly record struct FxQuadVertex(Vector3 Position, Vector2 Uv);

   [StructLayout(LayoutKind.Sequential)]
   private struct SkyConstants
   {
      public Matrix4x4 InvVP;
      public Vector4 CamPosTime;
      public Vector4 Params;
      public Vector4 SkyZenith;
      public Vector4 SkyHorizon;
      public Vector4 Primary;
      public Vector4 Crimson;
      public Vector4 Secondary;
   }

   [StructLayout(LayoutKind.Sequential)]
   private struct BuildingConstants
   {
      public Matrix4x4 VP;
      public Vector4 CamPosTime;
      public Vector4 Params;
      public Vector4 SkyZenith;
      public Vector4 SkyHorizon;
      public Vector4 FogColor;
      public Vector4 MetalBase;
      public Vector4 Primary;
      public Vector4 Bright;
      public Vector4 Secondary;
      public Vector4 Amber;
      public Vector4 Crimson;
      public Vector4 HeroLoads0;
      public Vector4 HeroLoads1;
      public Vector4 HeroBottleneckB;
   }

   [StructLayout(LayoutKind.Sequential)]
   private struct FloorConstants
   {
      public Matrix4x4 VP;
      public Vector4 CamPosTime;
      public Vector4 Params;
      public Vector4 FloorBase;
      public Vector4 SkyHorizon;
      public Vector4 FogColor;
      public Vector4 Primary;
      public Vector4 Bright;
      public Vector4 Secondary;
      public Vector4 Amber;
      public Vector4 Crimson;
   }

   [StructLayout(LayoutKind.Sequential)]
   private struct HighwayConstants
   {
      public Matrix4x4 VP;
      public Vector4 CamPosTime;
      public Vector4 Params;
      public Vector4 Primary;
      public Vector4 Bright;
      public Vector4 Secondary;
      public Vector4 Amber;
      public Vector4 Crimson;
      public Vector4 FogColor;
   }

   [StructLayout(LayoutKind.Sequential)]
   private struct PacketConstants
   {
      public Matrix4x4 VP;
      public Vector4 CamPosMirror;
   }

   [StructLayout(LayoutKind.Sequential)]
   private struct FxConstants
   {
      public Matrix4x4 VP;
      public Matrix4x4 Model;
      public Vector4 Params;
      public Vector4 ColorAAndType;
      public Vector4 ColorB;
      public Vector4 CamPos;
   }

   [StructLayout(LayoutKind.Sequential)]
   private struct BlurConstants
   {
      public Vector4 Dir;
   }

   [StructLayout(LayoutKind.Sequential)]
   private struct CompositeConstants
   {
      public Vector4 Params;
      public Vector4 Resolution;
      public Vector4 VirtualUvRect;
   }
}

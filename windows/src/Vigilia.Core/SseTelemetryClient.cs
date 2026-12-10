using System.Diagnostics;

namespace Vigilia.Core;

/// <summary>
/// Streams live <see cref="VigiliaSnapshot"/> updates over Server-Sent Events or generates demo ticks in the background.
/// </summary>
public sealed class SseTelemetryClient : IDisposable
{
   private const string SseDataPrefix = "data:";
   private const int DemoTickIntervalMs = 1000;
   private const int ReconnectDelayMs = 3000;

   private readonly HttpClient _http;
   private readonly string _baseUrl;
   private readonly bool _redacted;
   private readonly bool _demoMode;
   private readonly Lock _sync = new();
   private readonly CancellationTokenSource _cts = new();

   private VigiliaSnapshot? _latest;
   private TelemetryConnectionState _state;
   private Task? _worker;

   /// <summary>
   /// Initializes a new <see cref="SseTelemetryClient"/> targeting the given daemon URL or demo loop.
   /// </summary>
   /// <param name="baseUrl">Base HTTP URL of the Vigilia daemon.</param>
   /// <param name="redacted">Whether incoming or generated snapshots should be redacted.</param>
   /// <param name="demoMode">Whether to emit synthetic demo snapshots instead of connecting via SSE.</param>
   /// <param name="handler">Optional custom <see cref="HttpMessageHandler"/> for testing or transport overrides.</param>
   public SseTelemetryClient(string baseUrl, bool redacted, bool demoMode, HttpMessageHandler? handler = null)
   {
      _baseUrl = baseUrl.TrimEnd('/');
      _redacted = redacted;
      _demoMode = demoMode;
      _state = demoMode ? TelemetryConnectionState.Demo : TelemetryConnectionState.Reconnecting;
      _http = handler is null ? new HttpClient() : new HttpClient(handler, disposeHandler: true);
      _http.Timeout = Timeout.InfiniteTimeSpan;
   }

   /// <summary>
   /// Starts the background telemetry ingestion or demo loop if it has not already been started.
   /// </summary>
   public void Start()
   {
      if(_worker is not null)
      {
         return;
      }

      _worker = _demoMode
         ? Task.Run(() => RunDemoLoopAsync(_cts.Token), _cts.Token)
         : Task.Run(() => RunSseLoopAsync(_cts.Token), _cts.Token);
   }

   /// <summary>
   /// Atomically reads the most recently received snapshot and current connection state.
   /// </summary>
   /// <returns>A tuple containing the latest <see cref="VigiliaSnapshot"/> (if any) and the connection state.</returns>
   public (VigiliaSnapshot? Snapshot, TelemetryConnectionState State) ReadCurrent()
   {
      lock(_sync)
      {
         return (_latest, _state);
      }
   }

   /// <summary>
   /// Extracts the trimmed JSON payload from an SSE <c>data:</c> line.
   /// </summary>
   /// <param name="line">Single text line read from an SSE stream.</param>
   /// <returns>The trimmed data payload, or <see langword="null"/> if the line is not a data event.</returns>
   public static string? ExtractSseDataLine(string line)
   {
      if(!line.StartsWith(SseDataPrefix, StringComparison.Ordinal))
      {
         return null;
      }

      return line[SseDataPrefix.Length..].Trim();
   }

   /// <summary>
   /// Periodically generates synthetic demo snapshots until cancellation is requested.
   /// </summary>
   /// <param name="ct">Cancellation token signaling shutdown.</param>
   /// <returns>A task representing the background demo loop.</returns>
   private async Task RunDemoLoopAsync(CancellationToken ct)
   {
      long tick = 0;
      while(!ct.IsCancellationRequested)
      {
         VigiliaSnapshot snap = DemoSnapshotGenerator.Generate(tick++, _redacted);
         lock(_sync)
         {
            _latest = snap;
            _state = TelemetryConnectionState.Demo;
         }

         try
         {
            await Task.Delay(DemoTickIntervalMs, ct).ConfigureAwait(false);
         }
         catch(OperationCanceledException)
         {
            break;
         }
      }
   }

   /// <summary>
   /// Maintains a resilient SSE connection to the daemon stream with automatic reconnect delays.
   /// </summary>
   /// <param name="ct">Cancellation token signaling shutdown.</param>
   /// <returns>A task representing the background SSE loop.</returns>
   private async Task RunSseLoopAsync(CancellationToken ct)
   {
      string url = _redacted
         ? string.Concat(_baseUrl, "/v1/stream?redacted=1")
         : string.Concat(_baseUrl, "/v1/stream");

      while(!ct.IsCancellationRequested)
      {
         try
         {
            await ConsumeSseConnectionAsync(url, ct).ConfigureAwait(false);
         }
         catch(OperationCanceledException)
         {
            break;
         }
         catch(Exception ex) when(ex is HttpRequestException or IOException or TaskCanceledException)
         {
            Debug.WriteLine(ex.Message);
         }

         MarkReconnecting();
         await DelaySafeAsync(ReconnectDelayMs, ct).ConfigureAwait(false);
      }
   }

   /// <summary>
   /// Opens a single HTTP SSE response stream and processes incoming data lines until EOF or cancellation.
   /// </summary>
   /// <param name="url">Full stream endpoint URL.</param>
   /// <param name="ct">Cancellation token signaling shutdown.</param>
   /// <returns>A task representing the active stream session.</returns>
   private async Task ConsumeSseConnectionAsync(string url, CancellationToken ct)
   {
      using var request = new HttpRequestMessage(HttpMethod.Get, url);
      using HttpResponseMessage response = await _http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, ct).ConfigureAwait(false);
      if(!response.IsSuccessStatusCode)
      {
         return;
      }

      await using Stream stream = await response.Content.ReadAsStreamAsync(ct).ConfigureAwait(false);
      using var reader = new StreamReader(stream);

      while(!ct.IsCancellationRequested)
      {
         string? line = await reader.ReadLineAsync(ct).ConfigureAwait(false);
         if(line is null)
         {
            break;
         }

         ProcessSseLine(line);
      }
   }

   /// <summary>
   /// Parses a single SSE line and publishes the resulting snapshot when valid JSON is received.
   /// </summary>
   /// <param name="line">Raw line read from the SSE response stream.</param>
   private void ProcessSseLine(string line)
   {
      string? payload = ExtractSseDataLine(line);
      if(payload is null)
      {
         return;
      }

      var parsed = VigiliaSnapshot.TryParseJson(payload);
      if(parsed is null)
      {
         return;
      }

      VigiliaSnapshot effective = _redacted ? parsed.WithRedaction() : parsed;
      lock(_sync)
      {
         _latest = effective;
         _state = TelemetryConnectionState.Connected;
      }
   }

   /// <summary>
   /// Marks the telemetry client state as reconnecting while awaiting the next stream attempt.
   /// </summary>
   private void MarkReconnecting()
   {
      lock(_sync)
      {
         _state = TelemetryConnectionState.Reconnecting;
      }
   }

   /// <summary>
   /// Delays for the specified duration while swallowing cancellation exceptions during shutdown.
   /// </summary>
   /// <param name="milliseconds">Delay duration in milliseconds.</param>
   /// <param name="ct">Cancellation token signaling shutdown.</param>
   /// <returns>A task completing after the delay or upon cancellation.</returns>
   private static async Task DelaySafeAsync(int milliseconds, CancellationToken ct)
   {
      try
      {
         await Task.Delay(milliseconds, ct).ConfigureAwait(false);
      }
      catch(OperationCanceledException)
      {
         // Graceful shutdown.
      }
   }

   /// <summary>
   /// Cancels the background worker and disposes the underlying HTTP client and cancellation token source.
   /// </summary>
   public void Dispose()
   {
      _cts.Cancel();
      _http.Dispose();
      _cts.Dispose();
   }
}

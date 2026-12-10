using System.Diagnostics;

namespace Vigilia.Core;

public sealed class SseTelemetryClient : IDisposable
{
   private readonly HttpClient _http;
   private readonly string _baseUrl;
   private readonly bool _redacted;
   private readonly bool _demoMode;
   private readonly Lock _sync = new();
   private readonly CancellationTokenSource _cts = new();

   private VigiliaSnapshot? _latest;
   private TelemetryConnectionState _state;
   private Task? _worker;

   public SseTelemetryClient(string baseUrl, bool redacted, bool demoMode, HttpMessageHandler? handler = null)
   {
      _baseUrl = baseUrl.TrimEnd('/');
      _redacted = redacted;
      _demoMode = demoMode;
      _state = demoMode ? TelemetryConnectionState.Demo : TelemetryConnectionState.Reconnecting;
      _http = handler is null ? new HttpClient() : new HttpClient(handler, disposeHandler: true);
      _http.Timeout = Timeout.InfiniteTimeSpan;
   }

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

   public (VigiliaSnapshot? Snapshot, TelemetryConnectionState State) ReadCurrent()
   {
      lock(_sync)
      {
         return (_latest, _state);
      }
   }

   public static string? ExtractSseDataLine(string line)
   {
      if(!line.StartsWith("data:", StringComparison.Ordinal))
      {
         return null;
      }

      return line[5..].Trim();
   }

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
            await Task.Delay(1000, ct).ConfigureAwait(false);
         }
         catch(OperationCanceledException)
         {
            break;
         }
      }
   }

   private async Task RunSseLoopAsync(CancellationToken ct)
   {
      string url = _redacted
         ? string.Concat(_baseUrl, "/v1/stream?redacted=1")
         : string.Concat(_baseUrl, "/v1/stream");

      while(!ct.IsCancellationRequested)
      {
         try
         {
            using var request = new HttpRequestMessage(HttpMethod.Get, url);
            using HttpResponseMessage response = await _http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, ct).ConfigureAwait(false);
            if(!response.IsSuccessStatusCode)
            {
               MarkReconnecting();
               await DelaySafeAsync(3000, ct).ConfigureAwait(false);
               continue;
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

               string? payload = ExtractSseDataLine(line);
               if(payload is null)
               {
                  continue;
               }

               var parsed = VigiliaSnapshot.TryParseJson(payload);
               if(parsed is not null)
               {
                  VigiliaSnapshot effective = _redacted ? parsed.WithRedaction() : parsed;
                  lock(_sync)
                  {
                     _latest = effective;
                     _state = TelemetryConnectionState.Connected;
                  }
               }
            }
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
         await DelaySafeAsync(3000, ct).ConfigureAwait(false);
      }
   }

   private void MarkReconnecting()
   {
      lock(_sync)
      {
         _state = TelemetryConnectionState.Reconnecting;
      }
   }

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

   public void Dispose()
   {
      _cts.Cancel();
      _http.Dispose();
      _cts.Dispose();
   }
}

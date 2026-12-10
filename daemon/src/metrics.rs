//! Safe, unprivileged local OS hardware metrics collector (CPU, RAM, GPU, sparkline).

use std::collections::VecDeque;
#[cfg(target_os = "windows")]
use std::os::windows::process::CommandExt;
use std::process::Command;

use sysinfo::{CpuRefreshKind, MemoryRefreshKind, RefreshKind, System};

use crate::protocol::{MAX_SPARKLINE_POINTS, composite_load};

/// Win32 process creation flag (`CREATE_NO_WINDOW`) preventing console window flashes on Windows.
#[cfg(target_os = "windows")]
const WINDOWS_CREATE_NO_WINDOW: u32 = 0x0800_0000;

/// Minimum valid percentage bound.
const MIN_PERCENT: f32 = 0.0;

/// Maximum valid percentage bound.
const MAX_PERCENT: f32 = 100.0;

/// Percentage multiplier in `f64` precision for RAM utilization calculations.
const PERCENT_SCALE_F64: f64 = 100.0;

/// Binary kibibyte factor used to derive GiB and MiB conversions.
const BYTES_PER_KIB: f64 = 1_024.0;

/// Number of bytes per gibibyte (`1024^3`).
const BYTES_PER_GIB: f64 = BYTES_PER_KIB * BYTES_PER_KIB * BYTES_PER_KIB;

/// Number of mebibytes per gibibyte used to convert `nvidia-smi` VRAM totals.
const MIB_PER_GIB: f32 = 1_024.0;

/// Number of hardware sampling ticks between external GPU probe subprocess invocations.
const GPU_PROBE_INTERVAL_TICKS: u64 = 3;

/// CPU or GPU utilization threshold percentage considered sustained high load.
const HIGH_LOAD_THRESHOLD_PERCENT: f32 = 85.0;

/// Consecutive high-load ticks required before raising a CPU or GPU warning badge.
const SUSTAINED_LOAD_WARNING_TICKS: u32 = 5;

/// RAM utilization threshold percentage that triggers a memory pressure warning badge.
const MEMORY_PRESSURE_THRESHOLD_PERCENT: f32 = 92.0;

/// Estimated fraction of Apple Silicon unified memory available to Metal/GPU workloads.
const APPLE_UNIFIED_VRAM_FRACTION: f32 = 0.75;

/// Decimal rounding multiplier for formatting metrics to one decimal place.
const TENTHS_ROUNDING_SCALE: f32 = 10.0;

/// Snapshot of local machine hardware telemetry.
#[derive(Debug, Clone, PartialEq)]
pub struct HardwareSample {
   /// CPU utilization percentage (0..100).
   pub cpu_percent: f32,
   /// RAM utilization percentage (0..100).
   pub ram_percent: f32,
   /// Used RAM in GiB.
   pub ram_used_gb: f32,
   /// Total RAM in GiB.
   pub ram_total_gb: f32,
   /// Logical CPU core count.
   pub cpu_cores: Option<u32>,
   /// GPU utilization percentage (0..100), if probe succeeded.
   pub gpu_percent: Option<f32>,
   /// Total GPU VRAM (or Apple Silicon unified budget) in GiB, if available.
   pub gpu_vram_gb: Option<f32>,
   /// Rolling 60-sample composite load sparkline.
   pub sparkline: Vec<f32>,
   /// Overload or thermal warning badge text, if any.
   pub warning: Option<String>,
}

/// Stateful collector maintaining rolling CPU diffs and sparkline history.
pub struct HardwareCollector {
   sys: System,
   sparkline: VecDeque<f32>,
   sustained_high_ticks: u32,
   sample_tick: u64,
   cached_gpu_percent: Option<f32>,
   cached_gpu_vram_gb: Option<f32>,
}

impl Default for HardwareCollector {
   /// Returns a freshly initialized [`HardwareCollector`] via [`HardwareCollector::new`].
   fn default() -> Self {
      Self::new()
   }
}

impl HardwareCollector {
   /// Initializes a [`HardwareCollector`] and primes initial `sysinfo` CPU and memory readings.
   #[must_use]
   pub fn new() -> Self {
      let mut sys = System::new_with_specifics(RefreshKind::nothing().with_cpu(CpuRefreshKind::nothing().with_cpu_usage()).with_memory(MemoryRefreshKind::everything()));
      sys.refresh_cpu_usage();
      sys.refresh_memory();
      Self {
         sys,
         sparkline: VecDeque::with_capacity(MAX_SPARKLINE_POINTS),
         sustained_high_ticks: 0,
         sample_tick: 0,
         cached_gpu_percent: None,
         cached_gpu_vram_gb: None,
      }
   }

   /// Captures a fresh [`HardwareSample`], periodically refreshes GPU telemetry, updates the
   /// rolling [`MAX_SPARKLINE_POINTS`] sparkline, and evaluates sustained overload warnings.
   pub fn sample(&mut self) -> HardwareSample {
      self.sys.refresh_cpu_usage();
      self.sys.refresh_memory();

      let cpu_percent = self.sys.global_cpu_usage().clamp(MIN_PERCENT, MAX_PERCENT);
      let cpu_cores = u32::try_from(self.sys.cpus().len()).ok().filter(|&c| c > 0);
      let total_bytes = self.sys.total_memory();
      let used_bytes = self.sys.used_memory();
      let (ram_used_gb, ram_total_gb, ram_percent) = compute_ram_metrics(used_bytes, total_bytes);
      if self.sample_tick % GPU_PROBE_INTERVAL_TICKS == 0 {
         let (gpu_pct, gpu_vram) = probe_gpu_metrics(ram_total_gb);
         self.cached_gpu_percent = gpu_pct;
         if gpu_vram.is_some() {
            self.cached_gpu_vram_gb = gpu_vram;
         }
      }
      self.sample_tick = self.sample_tick.wrapping_add(1);
      let gpu_percent = self.cached_gpu_percent;
      let gpu_vram_gb = self.cached_gpu_vram_gb;

      let composite = composite_load(cpu_percent, ram_percent, gpu_percent);
      if self.sparkline.len() >= MAX_SPARKLINE_POINTS {
         let _ = self.sparkline.pop_front();
      }
      self.sparkline.push_back(round1(composite));

      let is_hot = cpu_percent >= HIGH_LOAD_THRESHOLD_PERCENT || gpu_percent.is_some_and(|g| g >= HIGH_LOAD_THRESHOLD_PERCENT);
      if is_hot {
         self.sustained_high_ticks = self.sustained_high_ticks.saturating_add(1);
      } else {
         self.sustained_high_ticks = 0;
      }

      let warning = compute_warning(cpu_percent, gpu_percent, ram_percent, self.sustained_high_ticks);

      HardwareSample {
         cpu_percent: round1(cpu_percent),
         ram_percent: round1(ram_percent),
         ram_used_gb: round1(ram_used_gb),
         ram_total_gb: round1(ram_total_gb),
         cpu_cores,
         gpu_percent: gpu_percent.map(round1),
         gpu_vram_gb: gpu_vram_gb.map(round1),
         sparkline: self.sparkline.iter().copied().collect(),
         warning,
      }
   }
}

/// Converts raw `used_bytes` and `total_bytes` counts into `(used_gb, total_gb, ram_percent)`.
///
/// Returns `(0.0, 0.0, 0.0)` when `total_bytes` is zero.
#[must_use]
#[allow(clippy::cast_precision_loss, clippy::cast_possible_truncation)]
pub fn compute_ram_metrics(used_bytes: u64, total_bytes: u64) -> (f32, f32, f32) {
   if total_bytes == 0 {
      return (0.0, 0.0, 0.0);
   }
   let used_gb = (used_bytes as f64 / BYTES_PER_GIB) as f32;
   let total_gb = (total_bytes as f64 / BYTES_PER_GIB) as f32;
   let pct = ((used_bytes as f64 / total_bytes as f64) * PERCENT_SCALE_F64).clamp(f64::from(MIN_PERCENT), f64::from(MAX_PERCENT)) as f32;
   (used_gb, total_gb, pct)
}

/// Evaluates `cpu`, optional `gpu`, `ram`, and `sustained_ticks` to emit an optional overload
/// warning badge (`"HIGH GPU LOAD"`, `"HIGH CPU LOAD"`, or `"MEM PRESSURE"`).
///
/// Returns `None` when all utilization metrics remain below threshold.
#[must_use]
pub fn compute_warning(cpu: f32, gpu: Option<f32>, ram: f32, sustained_ticks: u32) -> Option<String> {
   if sustained_ticks >= SUSTAINED_LOAD_WARNING_TICKS {
      if gpu.is_some_and(|g| g >= HIGH_LOAD_THRESHOLD_PERCENT) {
         return Some("HIGH GPU LOAD".to_owned());
      }
      if cpu >= HIGH_LOAD_THRESHOLD_PERCENT {
         return Some("HIGH CPU LOAD".to_owned());
      }
   }
   if ram >= MEMORY_PRESSURE_THRESHOLD_PERCENT {
      return Some("MEM PRESSURE".to_owned());
   }
   None
}

/// Parses `nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits` `stdout`
/// into an averaged, clamped GPU utilization percentage.
///
/// Returns `None` if no finite numeric utilization readings are present.
#[must_use]
pub fn parse_nvidia_smi_output(stdout: &str) -> Option<f32> {
   let mut sum = 0.0_f32;
   let mut count = 0_u32;
   for line in stdout.lines() {
      let trimmed = line.trim();
      if let Ok(val) = trimmed.parse::<f32>()
         && val.is_finite()
      {
         sum += val.clamp(MIN_PERCENT, MAX_PERCENT);
         count += 1;
      }
   }
   if count == 0 {
      None
   } else {
      #[allow(clippy::cast_precision_loss)]
      Some((sum / count as f32).clamp(MIN_PERCENT, MAX_PERCENT))
   }
}

/// Parses macOS `ioreg -r -d 1 -w 0 -c IOAccelerator` `stdout` for unprivileged
/// Apple Silicon `"Device Utilization %"` without requiring `sudo powermetrics`.
///
/// Returns the first clamped utilization percentage found, or `None` if absent.
#[must_use]
pub fn parse_ioreg_gpu_output(stdout: &str) -> Option<f32> {
   for key in ["\"Device Utilization %\"=", "\"Renderer Utilization %\"="] {
      if let Some(pos) = stdout.find(key) {
         let rest = &stdout[pos + key.len()..];
         let digits: String = rest.chars().skip_while(|c| c.is_whitespace()).take_while(|c| c.is_ascii_digit() || *c == '.').collect();
         if let Ok(val) = digits.parse::<f32>()
            && val.is_finite()
         {
            return Some(val.clamp(MIN_PERCENT, MAX_PERCENT));
         }
      }
   }
   None
}

/// Parses `nvidia-smi --query-gpu=utilization.gpu,memory.total --format=csv,noheader,nounits` `stdout`
/// into `(average_gpu_percent, total_vram_gb)`.
///
/// Returns `(None, None)` when no valid GPU utilization or VRAM rows are found.
#[must_use]
pub fn parse_nvidia_smi_metrics(stdout: &str) -> (Option<f32>, Option<f32>) {
   let mut util_sum = 0.0_f32;
   let mut util_count = 0_u32;
   let mut vram_mib_sum = 0.0_f32;
   for line in stdout.lines() {
      let mut parts = line.split(',');
      if let Some(u_str) = parts.next()
         && let Ok(val) = u_str.trim().parse::<f32>()
         && val.is_finite()
      {
         util_sum += val.clamp(MIN_PERCENT, MAX_PERCENT);
         util_count += 1;
      }
      if let Some(m_str) = parts.next()
         && let Ok(mib) = m_str.trim().parse::<f32>()
         && mib.is_finite()
         && mib > 0.0
      {
         vram_mib_sum += mib;
      }
   }
   #[allow(clippy::cast_precision_loss)]
   let util = if util_count == 0 {
      None
   } else {
      Some((util_sum / util_count as f32).clamp(MIN_PERCENT, MAX_PERCENT))
   };
   let vram_gb = if vram_mib_sum > 0.0 { Some(vram_mib_sum / MIB_PER_GIB) } else { None };
   (util, vram_gb)
}

/// Configures `cmd` with [`WINDOWS_CREATE_NO_WINDOW`] on Windows so background
/// GPU probe subprocesses never flash a console window on the desktop.
fn suppress_console_window(cmd: &mut Command) {
   #[cfg(target_os = "windows")]
   cmd.creation_flags(WINDOWS_CREATE_NO_WINDOW);
   #[cfg(not(target_os = "windows"))]
   let _ = cmd;
}

/// Probes local GPU utilization and VRAM via `ioreg` on macOS (estimating unified VRAM from
/// `ram_total_gb`) or `nvidia-smi` on Windows/Linux.
///
/// Returns `(None, None)` if the probe tool is unavailable or exits with an error.
fn probe_gpu_metrics(ram_total_gb: f32) -> (Option<f32>, Option<f32>) {
   if cfg!(target_os = "macos") {
      let mut cmd = Command::new("ioreg");
      cmd.args(["-r", "-d", "1", "-w", "0", "-c", "IOAccelerator"]);
      suppress_console_window(&mut cmd);
      let Ok(output) = cmd.output() else {
         return (None, None);
      };
      if !output.status.success() {
         return (None, None);
      }
      let text = String::from_utf8_lossy(&output.stdout);
      let util = parse_ioreg_gpu_output(&text);
      let vram = if util.is_some() && ram_total_gb > 1.0 {
         Some(ram_total_gb * APPLE_UNIFIED_VRAM_FRACTION)
      } else {
         None
      };
      return (util, vram);
   }

   let mut cmd = Command::new("nvidia-smi");
   cmd.args(["--query-gpu=utilization.gpu,memory.total", "--format=csv,noheader,nounits"]);
   suppress_console_window(&mut cmd);
   let Ok(output) = cmd.output() else {
      return (None, None);
   };
   if !output.status.success() {
      return (None, None);
   }
   let text = String::from_utf8_lossy(&output.stdout);
   parse_nvidia_smi_metrics(&text)
}

/// Rounds `value` to a single decimal place for compact wire serialization.
fn round1(value: f32) -> f32 {
   (value * TENTHS_ROUNDING_SCALE).round() / TENTHS_ROUNDING_SCALE
}

/// Unit tests for GPU parsers and overload warning thresholds.
#[cfg(test)]
mod tests {
   use super::*;

   /// Expected single-GPU utilization percentage in `nvidia-smi` fixture tests.
   const EXPECTED_SINGLE_GPU_PERCENT: f32 = 42.0;

   /// Expected averaged multi-GPU utilization percentage in `nvidia-smi` fixture tests.
   const EXPECTED_MULTI_GPU_PERCENT: f32 = 40.0;

   /// Expected single-GPU VRAM in GiB for `24576` MiB fixture.
   const EXPECTED_SINGLE_GPU_VRAM_GB: f32 = 24.0;

   /// Expected summed multi-GPU VRAM in GiB for two `16384` MiB fixtures.
   const EXPECTED_MULTI_GPU_VRAM_GB: f32 = 32.0;

   /// Expected Apple Silicon utilization percentage from the `ioreg` fixture.
   const EXPECTED_IOREG_GPU_PERCENT: f32 = 37.0;

   /// High CPU utilization fixture exceeding [`HIGH_LOAD_THRESHOLD_PERCENT`].
   const TEST_HIGH_CPU_PERCENT: f32 = 90.0;

   /// High GPU utilization fixture exceeding [`HIGH_LOAD_THRESHOLD_PERCENT`].
   const TEST_HIGH_GPU_PERCENT: f32 = 91.0;

   /// High RAM utilization fixture exceeding [`MEMORY_PRESSURE_THRESHOLD_PERCENT`].
   const TEST_HIGH_RAM_PERCENT: f32 = 95.0;

   /// Nominal utilization fixture well below all warning thresholds.
   const TEST_NORMAL_LOAD_PERCENT: f32 = 40.0;

   /// Low CPU utilization fixture used when isolating memory pressure warnings.
   const TEST_LOW_LOAD_PERCENT: f32 = 20.0;

   /// Sub-threshold sustained tick count that must not raise a warning yet.
   const TEST_BELOW_THRESHOLD_TICKS: u32 = 3;

   /// Verifies single-GPU, multi-GPU, and invalid `nvidia-smi` utilization parsing.
   #[test]
   fn parses_nvidia_smi_single_and_multi_gpu() {
      assert_eq!(parse_nvidia_smi_output("42\n"), Some(EXPECTED_SINGLE_GPU_PERCENT));
      assert_eq!(parse_nvidia_smi_output("20\n60\n"), Some(EXPECTED_MULTI_GPU_PERCENT));
      assert_eq!(parse_nvidia_smi_output("N/A\n"), None);
   }

   /// Verifies combined `nvidia-smi` utilization averaging and VRAM MiB-to-GiB summation.
   #[test]
   fn parses_nvidia_smi_utilization_and_vram() {
      assert_eq!(parse_nvidia_smi_metrics("42, 24576\n"), (Some(EXPECTED_SINGLE_GPU_PERCENT), Some(EXPECTED_SINGLE_GPU_VRAM_GB)));
      assert_eq!(parse_nvidia_smi_metrics("20, 16384\n60, 16384\n"), (Some(EXPECTED_MULTI_GPU_PERCENT), Some(EXPECTED_MULTI_GPU_VRAM_GB)));
      assert_eq!(parse_nvidia_smi_metrics("N/A, N/A\n"), (None, None));
   }

   /// Verifies unprivileged macOS `ioreg` GPU utilization extraction.
   #[test]
   fn parses_macos_ioreg_gpu_utilization() {
      let sample = r#""PerformanceStatistics" = {"Device Utilization %"=37,"Renderer Utilization %"=31}"#;
      assert_eq!(parse_ioreg_gpu_output(sample), Some(EXPECTED_IOREG_GPU_PERCENT));
      assert_eq!(parse_ioreg_gpu_output("unrelated output"), None);
   }

   /// Verifies sustained CPU/GPU overload warning hysteresis and immediate memory pressure warnings.
   #[test]
   fn warns_on_sustained_high_load_or_mem_pressure() {
      assert_eq!(compute_warning(TEST_HIGH_CPU_PERCENT, None, TEST_NORMAL_LOAD_PERCENT, TEST_BELOW_THRESHOLD_TICKS), None);
      assert_eq!(
         compute_warning(TEST_HIGH_CPU_PERCENT, None, TEST_NORMAL_LOAD_PERCENT, SUSTAINED_LOAD_WARNING_TICKS),
         Some("HIGH CPU LOAD".to_owned())
      );
      assert_eq!(
         compute_warning(TEST_NORMAL_LOAD_PERCENT, Some(TEST_HIGH_GPU_PERCENT), TEST_NORMAL_LOAD_PERCENT, SUSTAINED_LOAD_WARNING_TICKS),
         Some("HIGH GPU LOAD".to_owned())
      );
      assert_eq!(compute_warning(TEST_LOW_LOAD_PERCENT, None, TEST_HIGH_RAM_PERCENT, 0), Some("MEM PRESSURE".to_owned()));
   }
}

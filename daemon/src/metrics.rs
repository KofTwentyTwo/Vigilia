//! Safe, unprivileged local OS hardware metrics collector (CPU, RAM, GPU, sparkline).

use std::collections::VecDeque;
use std::process::Command;

use sysinfo::{CpuRefreshKind, MemoryRefreshKind, RefreshKind, System};

use crate::protocol::{MAX_SPARKLINE_POINTS, composite_load};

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
   fn default() -> Self {
      Self::new()
   }
}

impl HardwareCollector {
   /// Initializes the hardware collector and primes initial CPU readings.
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

   /// Captures a fresh hardware sample and updates the rolling sparkline.
   pub fn sample(&mut self) -> HardwareSample {
      self.sys.refresh_cpu_usage();
      self.sys.refresh_memory();

      let cpu_percent = self.sys.global_cpu_usage().clamp(0.0, 100.0);
      let cpu_cores = u32::try_from(self.sys.cpus().len()).ok().filter(|&c| c > 0);
      let total_bytes = self.sys.total_memory();
      let used_bytes = self.sys.used_memory();
      let (ram_used_gb, ram_total_gb, ram_percent) = compute_ram_metrics(used_bytes, total_bytes);
      if self.sample_tick % 3 == 0 {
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

      let is_hot = cpu_percent >= 85.0 || gpu_percent.is_some_and(|g| g >= 85.0);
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

/// Converts raw byte counts into `(used_gb, total_gb, ram_percent)`.
#[must_use]
#[allow(clippy::cast_precision_loss, clippy::cast_possible_truncation)]
pub fn compute_ram_metrics(used_bytes: u64, total_bytes: u64) -> (f32, f32, f32) {
   const GIB: f64 = 1024.0 * 1024.0 * 1024.0;
   if total_bytes == 0 {
      return (0.0, 0.0, 0.0);
   }
   let used_gb = (used_bytes as f64 / GIB) as f32;
   let total_gb = (total_bytes as f64 / GIB) as f32;
   let pct = ((used_bytes as f64 / total_bytes as f64) * 100.0).clamp(0.0, 100.0) as f32;
   (used_gb, total_gb, pct)
}

/// Computes an optional overload warning label when sustained thresholds trip.
#[must_use]
pub fn compute_warning(cpu: f32, gpu: Option<f32>, ram: f32, sustained_ticks: u32) -> Option<String> {
   if sustained_ticks >= 5 {
      if gpu.is_some_and(|g| g >= 85.0) {
         return Some("HIGH GPU LOAD".to_owned());
      }
      if cpu >= 85.0 {
         return Some("HIGH CPU LOAD".to_owned());
      }
   }
   if ram >= 92.0 {
      return Some("MEM PRESSURE".to_owned());
   }
   None
}

/// Parses `nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits` output.
#[must_use]
pub fn parse_nvidia_smi_output(stdout: &str) -> Option<f32> {
   let mut sum = 0.0_f32;
   let mut count = 0_u32;
   for line in stdout.lines() {
      let trimmed = line.trim();
      if let Ok(val) = trimmed.parse::<f32>()
         && val.is_finite()
      {
         sum += val.clamp(0.0, 100.0);
         count += 1;
      }
   }
   if count == 0 {
      None
   } else {
      #[allow(clippy::cast_precision_loss)]
      Some((sum / count as f32).clamp(0.0, 100.0))
   }
}

/// Parses macOS `ioreg -r -d 1 -w 0 -c IOAccelerator` output for unprivileged
/// Apple Silicon `"Device Utilization %"` without requiring `sudo powermetrics`.
#[must_use]
pub fn parse_ioreg_gpu_output(stdout: &str) -> Option<f32> {
   for key in ["\"Device Utilization %\"=", "\"Renderer Utilization %\"="] {
      if let Some(pos) = stdout.find(key) {
         let rest = &stdout[pos + key.len()..];
         let digits: String = rest.chars().skip_while(|c| c.is_whitespace()).take_while(|c| c.is_ascii_digit() || *c == '.').collect();
         if let Ok(val) = digits.parse::<f32>()
            && val.is_finite()
         {
            return Some(val.clamp(0.0, 100.0));
         }
      }
   }
   None
}

/// Parses `nvidia-smi --query-gpu=utilization.gpu,memory.total --format=csv,noheader,nounits` output.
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
         util_sum += val.clamp(0.0, 100.0);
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
   let util = if util_count == 0 { None } else { Some((util_sum / util_count as f32).clamp(0.0, 100.0)) };
   let vram_gb = if vram_mib_sum > 0.0 { Some(vram_mib_sum / 1024.0) } else { None };
   (util, vram_gb)
}

fn probe_gpu_metrics(ram_total_gb: f32) -> (Option<f32>, Option<f32>) {
   if cfg!(target_os = "macos") {
      let Ok(output) = Command::new("ioreg").args(["-r", "-d", "1", "-w", "0", "-c", "IOAccelerator"]).output() else {
         return (None, None);
      };
      if !output.status.success() {
         return (None, None);
      }
      let text = String::from_utf8_lossy(&output.stdout);
      let util = parse_ioreg_gpu_output(&text);
      let vram = if util.is_some() && ram_total_gb > 1.0 { Some(ram_total_gb * 0.75) } else { None };
      return (util, vram);
   }

   let Ok(output) = Command::new("nvidia-smi").args(["--query-gpu=utilization.gpu,memory.total", "--format=csv,noheader,nounits"]).output() else {
      return (None, None);
   };
   if !output.status.success() {
      return (None, None);
   }
   let text = String::from_utf8_lossy(&output.stdout);
   parse_nvidia_smi_metrics(&text)
}

fn round1(value: f32) -> f32 {
   (value * 10.0).round() / 10.0
}

#[cfg(test)]
mod tests {
   use super::*;

   #[test]
   fn parses_nvidia_smi_single_and_multi_gpu() {
      assert_eq!(parse_nvidia_smi_output("42\n"), Some(42.0));
      assert_eq!(parse_nvidia_smi_output("20\n60\n"), Some(40.0));
      assert_eq!(parse_nvidia_smi_output("N/A\n"), None);
   }

   #[test]
   fn parses_nvidia_smi_utilization_and_vram() {
      assert_eq!(parse_nvidia_smi_metrics("42, 24576\n"), (Some(42.0), Some(24.0)));
      assert_eq!(parse_nvidia_smi_metrics("20, 16384\n60, 16384\n"), (Some(40.0), Some(32.0)));
      assert_eq!(parse_nvidia_smi_metrics("N/A, N/A\n"), (None, None));
   }

   #[test]
   fn parses_macos_ioreg_gpu_utilization() {
      let sample = r#""PerformanceStatistics" = {"Device Utilization %"=37,"Renderer Utilization %"=31}"#;
      assert_eq!(parse_ioreg_gpu_output(sample), Some(37.0));
      assert_eq!(parse_ioreg_gpu_output("unrelated output"), None);
   }

   #[test]
   fn warns_on_sustained_high_load_or_mem_pressure() {
      assert_eq!(compute_warning(90.0, None, 40.0, 3), None);
      assert_eq!(compute_warning(90.0, None, 40.0, 5), Some("HIGH CPU LOAD".to_owned()));
      assert_eq!(compute_warning(40.0, Some(91.0), 40.0, 5), Some("HIGH GPU LOAD".to_owned()));
      assert_eq!(compute_warning(20.0, None, 95.0, 0), Some("MEM PRESSURE".to_owned()));
   }
}

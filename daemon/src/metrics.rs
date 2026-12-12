//! Safe, unprivileged local OS hardware metrics collector (CPU, RAM, GPU, network, SSD/HDD storage, sparkline).

use std::collections::VecDeque;
#[cfg(target_os = "windows")]
use std::os::windows::process::CommandExt;
use std::process::Command;
use std::time::Instant;

use sysinfo::{CpuRefreshKind, DiskKind, Disks, MemoryRefreshKind, Networks, RefreshKind, System};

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

/// Decimal megabyte factor (`1,000,000` bytes) for network, RAM churn, and disk MB/s throughput.
const BYTES_PER_MB: f64 = 1_000_000.0;

/// Minimum elapsed seconds floor guarding throughput division against zero-delta samples.
const MIN_ELAPSED_SECS: f64 = 0.05;

/// Number of ticks between full disk capacity/list refreshes to avoid redundant volume enumeration.
const DISK_LIST_REFRESH_INTERVAL_TICKS: u64 = 12;

/// Number of ticks between OS-level negotiated network link-speed probes (~90 seconds).
const NET_LINK_PROBE_INTERVAL_TICKS: u64 = 60;

/// Baseline Gigabit link estimate per active physical non-virtual network interface.
const BASE_LINK_GBPS_PER_ACTIVE_NIC: f32 = 1.0;

/// Maximum estimated aggregate link capability tier in Gbps.
const MAX_ESTIMATED_LINK_GBPS: f32 = 25.0;

/// Single-direction throughput threshold (MB/s) above which an interface is inferred as at least 2.5 `GbE`.
const LINK_2P5G_MBPS_THRESHOLD: f32 = 135.0;

/// Single-direction throughput threshold (MB/s) above which an interface is inferred as at least 10 `GbE`.
const LINK_10G_MBPS_THRESHOLD: f32 = 340.0;

/// Inferred 2.5 `GbE` link capability in Gbps.
const LINK_TIER_2P5G: f32 = 2.5;

/// Inferred 10 `GbE` link capability in Gbps.
const LINK_TIER_10G: f32 = 10.0;

/// Bits per second per gigabit (`10^9`) used to convert OS link speeds to Gbps.
const BPS_PER_GBPS: f64 = 1_000_000_000.0;

/// Substrings identifying loopback, VPN, container, tunnel, or virtual interfaces excluded from physical NIC totals.
const VIRTUAL_INTERFACE_PATTERNS: &[&str] = &[
   "loopback",
   "utun",
   "tailscale",
   "wintun",
   "wg",
   "wireguard",
   "zerotier",
   "vethernet",
   "hyper-v",
   "docker",
   "veth",
   "vmnet",
   "bridge",
   "awdl",
   "llw",
   "anpi",
   "teredo",
   "isatap",
];

/// Pure storage disk sample passed into deterministic storage deduplication and aggregation.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DiskSnapshot {
   /// OS device or volume identifier (e.g. `\\?\Volume{...}` or `/dev/disk3s5`).
   pub name: String,
   /// Mount point path (e.g. `C:\` or `/System/Volumes/Data`).
   pub mount_point: String,
   /// Filesystem identifier (e.g. `NTFS`, `apfs`, `ext4`).
   pub file_system: String,
   /// Classified media type (`DiskKind::SSD`, `DiskKind::HDD`, or `DiskKind::Unknown`).
   pub kind: DiskKind,
   /// Whether the drive is removable media.
   pub is_removable: bool,
   /// Total capacity in bytes.
   pub total_space: u64,
   /// Available free space in bytes.
   pub available_space: u64,
   /// Combined read + write delta bytes since the previous refresh.
   pub io_delta_bytes: u64,
}

/// Pure network interface delta sample passed into deterministic network aggregation.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NetworkInterfaceSample {
   /// OS interface name (e.g. `Ethernet`, `en0`, `utun3`).
   pub name: String,
   /// Receive delta bytes since previous sample.
   pub received_bytes: u64,
   /// Transmit delta bytes since previous sample.
   pub transmitted_bytes: u64,
   /// Cumulative receive bytes since boot/interface bringup.
   pub total_received_bytes: u64,
   /// Cumulative transmit bytes since boot/interface bringup.
   pub total_transmitted_bytes: u64,
}

/// Sampled live network throughput and link capability across active physical interfaces.
#[derive(Debug, Clone, PartialEq)]
pub struct NetworkMetricsSample {
   /// Live aggregate receive throughput in MB/s.
   pub rx_mbps: f32,
   /// Live aggregate transmit throughput in MB/s.
   pub tx_mbps: f32,
   /// Negotiated or inferred physical link capability in Gbps, if an active physical NIC is present.
   pub link_gbps: Option<f32>,
}

/// Sampled SSD/NVMe and HDD storage capacities, fill levels, and live I/O rates.
#[derive(Debug, Clone, PartialEq)]
pub struct StorageMetricsSample {
   /// Total SSD/NVMe capacity in GiB, if confirmed SSD volumes are present.
   pub ssd_total_gb: Option<f32>,
   /// SSD/NVMe utilization percentage (0..100), if confirmed SSD volumes are present.
   pub ssd_used_percent: Option<f32>,
   /// Live SSD/NVMe I/O throughput in MB/s, if confirmed SSD volumes are present.
   pub ssd_io_mbps: Option<f32>,
   /// Total HDD capacity in GiB, if confirmed HDD volumes are present.
   pub hdd_total_gb: Option<f32>,
   /// HDD utilization percentage (0..100), if confirmed HDD volumes are present.
   pub hdd_used_percent: Option<f32>,
   /// Live HDD I/O throughput in MB/s, if confirmed HDD volumes are present.
   pub hdd_io_mbps: Option<f32>,
}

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
   /// Live memory working-set churn rate in MB/s (`|Δram_used| / dt`).
   pub ram_activity_mbps: Option<f32>,
   /// Logical CPU core count.
   pub cpu_cores: Option<u32>,
   /// GPU utilization percentage (0..100), if probe succeeded.
   pub gpu_percent: Option<f32>,
   /// Total GPU VRAM (or Apple Silicon unified budget) in GiB, if available.
   pub gpu_vram_gb: Option<f32>,
   /// Live network receive throughput in MB/s.
   pub net_rx_mbps: Option<f32>,
   /// Live network transmit throughput in MB/s.
   pub net_tx_mbps: Option<f32>,
   /// Estimated aggregate network link capability in Gbps.
   pub net_link_gbps: Option<f32>,
   /// Total SSD/NVMe capacity in GiB, if present.
   pub ssd_total_gb: Option<f32>,
   /// SSD/NVMe utilization percentage (0..100), if present.
   pub ssd_used_percent: Option<f32>,
   /// Live SSD/NVMe I/O throughput in MB/s, if present.
   pub ssd_io_mbps: Option<f32>,
   /// Total HDD capacity in GiB, if present.
   pub hdd_total_gb: Option<f32>,
   /// HDD utilization percentage (0..100), if present.
   pub hdd_used_percent: Option<f32>,
   /// Live HDD I/O throughput in MB/s, if present.
   pub hdd_io_mbps: Option<f32>,
   /// Rolling 60-sample composite load sparkline.
   pub sparkline: Vec<f32>,
   /// Overload or thermal warning badge text, if any.
   pub warning: Option<String>,
}

/// Stateful collector maintaining rolling CPU diffs, network/disk throughput deltas, and sparkline history.
pub struct HardwareCollector {
   sys: System,
   networks: Networks,
   disks: Disks,
   last_sample_at: Instant,
   sparkline: VecDeque<f32>,
   sustained_high_ticks: u32,
   sample_tick: u64,
   cached_gpu_percent: Option<f32>,
   cached_gpu_vram_gb: Option<f32>,
   cached_os_link_gbps: Option<f32>,
   prev_ram_used_bytes: Option<u64>,
   peak_net_dir_mbps: f32,
}

impl Default for HardwareCollector {
   /// Returns a freshly initialized [`HardwareCollector`] via [`HardwareCollector::new`].
   fn default() -> Self {
      Self::new()
   }
}

impl HardwareCollector {
   /// Initializes a [`HardwareCollector`] and primes initial `sysinfo` CPU, memory, network, and disk readings.
   #[must_use]
   pub fn new() -> Self {
      let mut sys = System::new_with_specifics(RefreshKind::nothing().with_cpu(CpuRefreshKind::nothing().with_cpu_usage()).with_memory(MemoryRefreshKind::everything()));
      sys.refresh_cpu_usage();
      sys.refresh_memory();
      let initial_ram_used = sys.used_memory();
      let networks = Networks::new_with_refreshed_list();
      let disks = Disks::new_with_refreshed_list();
      Self {
         sys,
         networks,
         disks,
         last_sample_at: Instant::now(),
         sparkline: VecDeque::with_capacity(MAX_SPARKLINE_POINTS),
         sustained_high_ticks: 0,
         sample_tick: 0,
         cached_gpu_percent: None,
         cached_gpu_vram_gb: None,
         cached_os_link_gbps: None,
         prev_ram_used_bytes: Some(initial_ram_used),
         peak_net_dir_mbps: 0.0,
      }
   }

   /// Captures a fresh [`HardwareSample`], periodically refreshes GPU, link speed, and disk lists,
   /// updates the rolling [`MAX_SPARKLINE_POINTS`] sparkline, and evaluates sustained overload warnings.
   #[allow(clippy::cast_precision_loss, clippy::cast_possible_truncation)]
   pub fn sample(&mut self) -> HardwareSample {
      let now = Instant::now();
      let elapsed_secs = now.saturating_duration_since(self.last_sample_at).as_secs_f64().max(MIN_ELAPSED_SECS);
      self.last_sample_at = now;

      self.sys.refresh_cpu_usage();
      self.sys.refresh_memory();
      self.networks.refresh(false);
      if self.sample_tick % DISK_LIST_REFRESH_INTERVAL_TICKS == 0 {
         self.disks.refresh(true);
      } else {
         self.disks.refresh(false);
      }

      let cpu_percent = self.sys.global_cpu_usage().clamp(MIN_PERCENT, MAX_PERCENT);
      let cpu_cores = u32::try_from(self.sys.cpus().len()).ok().filter(|&c| c > 0);
      let total_bytes = self.sys.total_memory();
      let used_bytes = self.sys.used_memory();
      let (ram_used_gb, ram_total_gb, ram_percent) = compute_ram_metrics(used_bytes, total_bytes);
      let ram_activity_mbps = self.prev_ram_used_bytes.map(|prev| {
         let delta_bytes = used_bytes.abs_diff(prev);
         ((delta_bytes as f64 / BYTES_PER_MB) / elapsed_secs) as f32
      });
      self.prev_ram_used_bytes = Some(used_bytes);

      if self.sample_tick % GPU_PROBE_INTERVAL_TICKS == 0 {
         let (gpu_pct, gpu_vram) = probe_gpu_metrics(ram_total_gb);
         self.cached_gpu_percent = gpu_pct;
         if gpu_vram.is_some() {
            self.cached_gpu_vram_gb = gpu_vram;
         }
      }
      if self.sample_tick % NET_LINK_PROBE_INTERVAL_TICKS == 0 {
         self.cached_os_link_gbps = probe_os_network_link_gbps();
      }
      self.sample_tick = self.sample_tick.wrapping_add(1);
      let gpu_percent = self.cached_gpu_percent;
      let gpu_vram_gb = self.cached_gpu_vram_gb;

      let net = self.sample_network_metrics(elapsed_secs);
      let storage = self.sample_storage_metrics(elapsed_secs);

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
         ram_activity_mbps: ram_activity_mbps.map(round1),
         cpu_cores,
         gpu_percent: gpu_percent.map(round1),
         gpu_vram_gb: gpu_vram_gb.map(round1),
         net_rx_mbps: Some(round1(net.rx_mbps)),
         net_tx_mbps: Some(round1(net.tx_mbps)),
         net_link_gbps: net.link_gbps.map(round1),
         ssd_total_gb: storage.ssd_total_gb.map(round1),
         ssd_used_percent: storage.ssd_used_percent.map(round1),
         ssd_io_mbps: storage.ssd_io_mbps.map(round1),
         hdd_total_gb: storage.hdd_total_gb.map(round1),
         hdd_used_percent: storage.hdd_used_percent.map(round1),
         hdd_io_mbps: storage.hdd_io_mbps.map(round1),
         sparkline: self.sparkline.iter().copied().collect(),
         warning,
      }
   }

   /// Computes live physical-interface network RX/TX MB/s and negotiated or conservatively inferred link Gbps.
   fn sample_network_metrics(&mut self, elapsed_secs: f64) -> NetworkMetricsSample {
      let samples: Vec<NetworkInterfaceSample> = self
         .networks
         .iter()
         .map(|(name, data)| NetworkInterfaceSample {
            name: name.clone(),
            received_bytes: data.received(),
            transmitted_bytes: data.transmitted(),
            total_received_bytes: data.total_received(),
            total_transmitted_bytes: data.total_transmitted(),
         })
         .collect();
      aggregate_network_metrics(&samples, elapsed_secs, self.cached_os_link_gbps, &mut self.peak_net_dir_mbps)
   }

   /// Aggregates confirmed SSD/NVMe and spinning HDD capacities, fill percentages, and live I/O throughput in MB/s.
   fn sample_storage_metrics(&self, elapsed_secs: f64) -> StorageMetricsSample {
      let snapshots: Vec<DiskSnapshot> = self
         .disks
         .iter()
         .map(|disk| {
            let usage = disk.usage();
            DiskSnapshot {
               name: disk.name().to_string_lossy().into_owned(),
               mount_point: disk.mount_point().to_string_lossy().into_owned(),
               file_system: disk.file_system().to_string_lossy().into_owned(),
               kind: disk.kind(),
               is_removable: disk.is_removable(),
               total_space: disk.total_space(),
               available_space: disk.available_space(),
               io_delta_bytes: usage.read_bytes.saturating_add(usage.written_bytes),
            }
         })
         .collect();
      aggregate_storage_disks(&snapshots, elapsed_secs)
   }
}

/// Returns `true` when `name` matches a loopback, VPN, container, tunnel, or virtual network interface.
#[must_use]
pub fn is_virtual_or_loopback_interface(name: &str) -> bool {
   let lower = name.trim().to_ascii_lowercase();
   if lower == "lo" || lower.starts_with("lo0") || lower.starts_with("br-") || lower.starts_with("gif") || lower.starts_with("stf") || lower.starts_with("ap1") {
      return true;
   }
   VIRTUAL_INTERFACE_PATTERNS.iter().any(|pat| lower.contains(pat))
}

/// Aggregates physical network interface deltas into decimal MB/s RX/TX and negotiated/inferred link capability.
///
/// Uses `max(rx, tx)` rather than `rx + tx` when inferring link tiers so full-duplex 1 `GbE` traffic does not
/// falsely promote to 2.5 `GbE`, and returns `link_gbps = None` when no active physical NIC is detected.
#[must_use]
#[allow(clippy::cast_precision_loss, clippy::cast_possible_truncation)]
pub fn aggregate_network_metrics(samples: &[NetworkInterfaceSample], elapsed_secs: f64, os_link_gbps: Option<f32>, peak_dir_mbps: &mut f32) -> NetworkMetricsSample {
   let safe_secs = elapsed_secs.max(MIN_ELAPSED_SECS);
   let mut rx_bytes: u64 = 0;
   let mut tx_bytes: u64 = 0;
   let mut active_physical_ifaces: u32 = 0;

   for iface in samples {
      if is_virtual_or_loopback_interface(&iface.name) {
         continue;
      }
      rx_bytes = rx_bytes.saturating_add(iface.received_bytes);
      tx_bytes = tx_bytes.saturating_add(iface.transmitted_bytes);
      if iface.received_bytes > 0 || iface.transmitted_bytes > 0 || iface.total_received_bytes > 0 || iface.total_transmitted_bytes > 0 {
         active_physical_ifaces = active_physical_ifaces.saturating_add(1);
      }
   }

   let rx_mbps = ((rx_bytes as f64 / BYTES_PER_MB) / safe_secs) as f32;
   let tx_mbps = ((tx_bytes as f64 / BYTES_PER_MB) / safe_secs) as f32;
   let max_dir_mbps = rx_mbps.max(tx_mbps);
   if max_dir_mbps > *peak_dir_mbps {
      *peak_dir_mbps = max_dir_mbps;
   }

   let link_gbps = if let Some(os_gbps) = os_link_gbps.filter(|v| v.is_finite() && *v > 0.0) {
      Some(os_gbps.min(MAX_ESTIMATED_LINK_GBPS))
   } else if active_physical_ifaces == 0 {
      None
   } else {
      let base_gbps = (active_physical_ifaces as f32 * BASE_LINK_GBPS_PER_ACTIVE_NIC).min(MAX_ESTIMATED_LINK_GBPS);
      let inferred = if *peak_dir_mbps >= LINK_10G_MBPS_THRESHOLD {
         base_gbps.max(LINK_TIER_10G)
      } else if *peak_dir_mbps >= LINK_2P5G_MBPS_THRESHOLD {
         base_gbps.max(LINK_TIER_2P5G)
      } else {
         base_gbps
      };
      Some(inferred)
   };

   NetworkMetricsSample {
      rx_mbps: rx_mbps.max(0.0),
      tx_mbps: tx_mbps.max(0.0),
      link_gbps,
   }
}

/// Extracts the parent APFS synthesized container prefix (e.g. `/dev/disk3s5` -> `/dev/disk3`) for deduplication.
#[must_use]
pub fn apfs_container_identity(device_name: &str) -> Option<String> {
   let trimmed = device_name.trim();
   let rest = trimmed.strip_prefix("/dev/disk")?;
   let disk_digits: String = rest.chars().take_while(char::is_ascii_digit).collect();
   if disk_digits.is_empty() {
      return None;
   }
   Some(format!("/dev/disk{disk_digits}"))
}

/// Deduplicates and aggregates confirmed SSD and HDD storage metrics from `disks`.
///
/// - Deduplicates Windows/Linux volumes by physical device/volume identity so multi-mount aliases are counted once.
/// - Deduplicates macOS APFS slices sharing one container so container capacity is counted once while I/O sums cleanly.
/// - Never classifies [`DiskKind::Unknown`] media as SSD.
#[must_use]
pub fn aggregate_storage_disks(disks: &[DiskSnapshot], elapsed_secs: f64) -> StorageMetricsSample {
   let mut seen_volumes = std::collections::HashSet::new();
   let mut apfs_containers: std::collections::HashMap<String, (DiskKind, u64, u64, u64)> = std::collections::HashMap::new();
   let mut ssd_total: u64 = 0;
   let mut ssd_avail: u64 = 0;
   let mut ssd_io: u64 = 0;
   let mut hdd_total: u64 = 0;
   let mut hdd_avail: u64 = 0;
   let mut hdd_io: u64 = 0;

   for disk in disks {
      if disk.is_removable || disk.total_space == 0 {
         continue;
      }
      if !matches!(disk.kind, DiskKind::SSD | DiskKind::HDD) {
         continue;
      }

      let is_apfs = disk.file_system.eq_ignore_ascii_case("apfs");
      if is_apfs && let Some(container_id) = apfs_container_identity(&disk.name) {
         let entry = apfs_containers.entry(container_id).or_insert((disk.kind, disk.total_space, disk.available_space, 0));
         entry.1 = entry.1.max(disk.total_space);
         entry.2 = entry.2.min(disk.available_space);
         entry.3 = entry.3.saturating_add(disk.io_delta_bytes);
         continue;
      }

      let identity = if disk.name.trim().is_empty() {
         disk.mount_point.trim().to_ascii_lowercase()
      } else {
         disk.name.trim().to_ascii_lowercase()
      };
      if !seen_volumes.insert(identity) {
         continue;
      }

      match disk.kind {
         DiskKind::SSD => {
            ssd_total = ssd_total.saturating_add(disk.total_space);
            ssd_avail = ssd_avail.saturating_add(disk.available_space);
            ssd_io = ssd_io.saturating_add(disk.io_delta_bytes);
         }
         DiskKind::HDD => {
            hdd_total = hdd_total.saturating_add(disk.total_space);
            hdd_avail = hdd_avail.saturating_add(disk.available_space);
            hdd_io = hdd_io.saturating_add(disk.io_delta_bytes);
         }
         DiskKind::Unknown(_) => {}
      }
   }

   for (kind, total, avail, io_bytes) in apfs_containers.into_values() {
      match kind {
         DiskKind::SSD => {
            ssd_total = ssd_total.saturating_add(total);
            ssd_avail = ssd_avail.saturating_add(avail);
            ssd_io = ssd_io.saturating_add(io_bytes);
         }
         DiskKind::HDD => {
            hdd_total = hdd_total.saturating_add(total);
            hdd_avail = hdd_avail.saturating_add(avail);
            hdd_io = hdd_io.saturating_add(io_bytes);
         }
         DiskKind::Unknown(_) => {}
      }
   }

   let safe_secs = elapsed_secs.max(MIN_ELAPSED_SECS);
   let ssd = summarize_storage_tier(ssd_total, ssd_avail, ssd_io, safe_secs);
   let hdd = summarize_storage_tier(hdd_total, hdd_avail, hdd_io, safe_secs);
   StorageMetricsSample {
      ssd_total_gb: ssd.0,
      ssd_used_percent: ssd.1,
      ssd_io_mbps: ssd.2,
      hdd_total_gb: hdd.0,
      hdd_used_percent: hdd.1,
      hdd_io_mbps: hdd.2,
   }
}

/// Converts aggregated disk byte counts into `(total_gb, used_percent, io_mbps)` or `(None, None, None)` when absent.
#[allow(clippy::cast_precision_loss, clippy::cast_possible_truncation)]
fn summarize_storage_tier(total_bytes: u64, avail_bytes: u64, io_bytes: u64, elapsed_secs: f64) -> (Option<f32>, Option<f32>, Option<f32>) {
   if total_bytes == 0 {
      return (None, None, None);
   }
   let used_bytes = total_bytes.saturating_sub(avail_bytes);
   let total_gb = (total_bytes as f64 / BYTES_PER_GIB) as f32;
   let used_pct = ((used_bytes as f64 / total_bytes as f64) * PERCENT_SCALE_F64).clamp(f64::from(MIN_PERCENT), f64::from(MAX_PERCENT)) as f32;
   let io_mbps = ((io_bytes as f64 / BYTES_PER_MB) / elapsed_secs) as f32;
   (Some(total_gb), Some(used_pct), Some(io_mbps.max(0.0)))
}

/// Parses an integer bits-per-second output string (e.g. from Windows `Get-NetAdapter`) into Gbps.
#[must_use]
#[allow(clippy::cast_precision_loss, clippy::cast_possible_truncation)]
pub fn parse_link_gbps_from_bps_output(stdout: &str) -> Option<f32> {
   let trimmed = stdout.trim();
   let bps: u64 = trimmed.parse().ok()?;
   if bps == 0 {
      return None;
   }
   let gbps = (bps as f64 / BPS_PER_GBPS) as f32;
   if gbps.is_finite() && gbps > 0.0 { Some(gbps) } else { None }
}

/// Parses macOS `ifconfig` `media:` lines to extract the highest active physical link rate in Gbps.
#[must_use]
pub fn parse_macos_ifconfig_link_gbps(stdout: &str) -> Option<f32> {
   let mut best_gbps: f32 = 0.0;
   for line in stdout.lines() {
      let lower = line.to_ascii_lowercase();
      if !lower.contains("media:") {
         continue;
      }
      if lower.contains("10gbase") {
         best_gbps = best_gbps.max(LINK_TIER_10G);
      } else if lower.contains("2500base") {
         best_gbps = best_gbps.max(LINK_TIER_2P5G);
      } else if lower.contains("1000base") {
         best_gbps = best_gbps.max(BASE_LINK_GBPS_PER_ACTIVE_NIC);
      }
   }
   if best_gbps > 0.0 { Some(best_gbps) } else { None }
}

/// Probes the OS for negotiated physical network link speed in Gbps without elevating privileges.
fn probe_os_network_link_gbps() -> Option<f32> {
   if cfg!(target_os = "windows") {
      let mut cmd = Command::new("powershell");
      cmd.args([
         "-NoProfile",
         "-Command",
         "((Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' } | Measure-Object -Property LinkSpeed -Maximum).Maximum)",
      ]);
      // Query numeric Speed (bps) across active physical NICs
      let mut bps_cmd = Command::new("powershell");
      bps_cmd.args([
         "-NoProfile",
         "-Command",
         "$s = (Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' } | Measure-Object -Property Speed -Sum).Sum; if ($s) { [uint64]$s }",
      ]);
      suppress_console_window(&mut bps_cmd);
      let _ = cmd;
      let output = bps_cmd.output().ok()?;
      if !output.status.success() {
         return None;
      }
      return parse_link_gbps_from_bps_output(&String::from_utf8_lossy(&output.stdout));
   }

   if cfg!(target_os = "macos") {
      let mut cmd = Command::new("ifconfig");
      cmd.arg("-u");
      suppress_console_window(&mut cmd);
      let output = cmd.output().ok()?;
      if !output.status.success() {
         return None;
      }
      return parse_macos_ifconfig_link_gbps(&String::from_utf8_lossy(&output.stdout));
   }

   None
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

   /// Verifies duplicate Windows volume aliases are counted once, APFS containers share capacity, and unknown media is never fabricated as SSD.
   #[test]
   fn storage_deduplication_and_unknown_media_classification() {
      const ONE_TIB: u64 = 1_099_511_627_776;
      const HALF_TIB: u64 = ONE_TIB / 2;
      const ONE_HUNDRED_MB: u64 = 100_000_000;
      const TWO_HUNDRED_MB: u64 = 200_000_000;

      // Windows duplicate mount aliases for one HDD volume + an Unknown disk that must NOT become an SSD.
      let win_disks = vec![
         DiskSnapshot {
            name: r"\\?\Volume{abc-123}\".to_owned(),
            mount_point: r"D:\".to_owned(),
            file_system: "NTFS".to_owned(),
            kind: DiskKind::HDD,
            is_removable: false,
            total_space: ONE_TIB,
            available_space: HALF_TIB,
            io_delta_bytes: ONE_HUNDRED_MB,
         },
         DiskSnapshot {
            name: r"\\?\Volume{abc-123}\".to_owned(),
            mount_point: r"C:\Mounts\Archive".to_owned(),
            file_system: "NTFS".to_owned(),
            kind: DiskKind::HDD,
            is_removable: false,
            total_space: ONE_TIB,
            available_space: HALF_TIB,
            io_delta_bytes: ONE_HUNDRED_MB,
         },
         DiskSnapshot {
            name: r"\\?\Volume{unknown-0}\".to_owned(),
            mount_point: r"Z:\".to_owned(),
            file_system: "NTFS".to_owned(),
            kind: DiskKind::Unknown(-1),
            is_removable: false,
            total_space: ONE_TIB,
            available_space: HALF_TIB,
            io_delta_bytes: ONE_HUNDRED_MB,
         },
      ];
      let win_res = aggregate_storage_disks(&win_disks, 1.0);
      assert_eq!(win_res.ssd_total_gb, None);
      assert_eq!(win_res.ssd_used_percent, None);
      assert!(win_res.hdd_total_gb.is_some_and(|gb| (gb - 1024.0).abs() < 1.0));
      assert!(win_res.hdd_io_mbps.is_some_and(|mbps| (mbps - 100.0).abs() < 0.5));

      // macOS APFS shared container across / and /System/Volumes/Data must count capacity once and sum I/O.
      let mac_disks = vec![
         DiskSnapshot {
            name: "/dev/disk3s1s1".to_owned(),
            mount_point: "/".to_owned(),
            file_system: "apfs".to_owned(),
            kind: DiskKind::SSD,
            is_removable: false,
            total_space: ONE_TIB,
            available_space: HALF_TIB,
            io_delta_bytes: ONE_HUNDRED_MB,
         },
         DiskSnapshot {
            name: "/dev/disk3s5".to_owned(),
            mount_point: "/System/Volumes/Data".to_owned(),
            file_system: "apfs".to_owned(),
            kind: DiskKind::SSD,
            is_removable: false,
            total_space: ONE_TIB,
            available_space: HALF_TIB,
            io_delta_bytes: TWO_HUNDRED_MB,
         },
      ];
      let mac_res = aggregate_storage_disks(&mac_disks, 1.0);
      assert!(mac_res.ssd_total_gb.is_some_and(|gb| (gb - 1024.0).abs() < 1.0));
      assert!(mac_res.ssd_io_mbps.is_some_and(|mbps| (mbps - 300.0).abs() < 0.5));
      assert_eq!(mac_res.hdd_total_gb, None);
   }

   /// Verifies virtual/VPN adapters are excluded, full-duplex 1 `GbE` is not falsely promoted, and OS link parsers work.
   #[test]
   fn network_aggregation_excludes_virtuals_and_prevents_false_promotion() {
      const NINETY_MB: u64 = 90_000_000;
      const ONE_GBPS_BPS: &str = "1000000000\r\n";

      let ifaces = vec![
         NetworkInterfaceSample {
            name: "Ethernet".to_owned(),
            received_bytes: NINETY_MB,
            transmitted_bytes: NINETY_MB,
            total_received_bytes: NINETY_MB,
            total_transmitted_bytes: NINETY_MB,
         },
         NetworkInterfaceSample {
            name: "Tailscale".to_owned(),
            received_bytes: NINETY_MB,
            transmitted_bytes: NINETY_MB,
            total_received_bytes: NINETY_MB,
            total_transmitted_bytes: NINETY_MB,
         },
         NetworkInterfaceSample {
            name: "utun3".to_owned(),
            received_bytes: NINETY_MB,
            transmitted_bytes: NINETY_MB,
            total_received_bytes: NINETY_MB,
            total_transmitted_bytes: NINETY_MB,
         },
      ];

      let mut peak: f32 = 0.0;
      let res = aggregate_network_metrics(&ifaces, 1.0, None, &mut peak);
      assert!((res.rx_mbps - 90.0).abs() < 0.5);
      assert!((res.tx_mbps - 90.0).abs() < 0.5);
      assert_eq!(res.link_gbps, Some(1.0));
      assert_eq!(parse_link_gbps_from_bps_output(ONE_GBPS_BPS), Some(1.0));
      assert_eq!(parse_macos_ifconfig_link_gbps("en0:\n\tmedia: autoselect (10Gbase-T <full-duplex>)\n"), Some(10.0));
   }
}

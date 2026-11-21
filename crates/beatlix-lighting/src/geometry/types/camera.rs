use serde::Deserialize;
use tsify_next::Tsify;

/// 1-point perspective camera (falls back to orthographic when focal_depth <= 0)
#[derive(Tsify, Deserialize, Debug, Clone, Copy)]
#[tsify(from_wasm_abi)]
#[serde(rename_all = "camelCase")]
pub struct CameraConfig {
  /// Convergence point where all depth lines meet, in normalized [0,1] screen coordinates
  pub vanishing_point: [f32; 2],
  /// Distance from the screen plane to the camera eye, controls perspective foreshortening
  pub focal_depth: f32,
}

impl Default for CameraConfig {
  fn default() -> Self {
    Self {
      vanishing_point: [0.5, 0.1],
      focal_depth: 1.5,
    }
  }
}

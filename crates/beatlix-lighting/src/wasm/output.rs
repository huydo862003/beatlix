use serde::Serialize;
use tsify_next::Tsify;

#[derive(Tsify, Serialize)]
#[tsify(into_wasm_abi)]
#[serde(rename_all = "camelCase")]
pub struct LightingOutput {
  pub surfaces: Vec<SurfaceLighting>,
}

#[derive(Tsify, Serialize)]
#[tsify(into_wasm_abi)]
#[serde(rename_all = "camelCase")]
pub struct SurfaceLighting {
  pub entity_id: String,
  pub lights: Vec<LightContribution>,
  /// Screen-space polygons of occluders closer to the camera than this surface
  pub foreground_cutouts: Vec<Vec<[f32; 2]>>,
  /// Scene-wide ambient light level
  pub ambient: f32,
}

#[derive(Tsify, Serialize)]
#[tsify(into_wasm_abi)]
#[serde(rename_all = "camelCase")]
pub struct ShadowLayer {
  /// Gaussian blur radius in normalized screen coordinates
  pub blur: f32,
  pub polygons: Vec<Vec<[f32; 2]>>,
}

#[derive(Tsify, Serialize)]
#[tsify(into_wasm_abi)]
#[serde(
  rename_all = "camelCase",
  rename_all_fields = "camelCase",
  tag = "type"
)]
pub enum LightFill {
  /// Uniform color fill from a directional light
  Solid {
    /// RGBA with pre-multiplied intensity in alpha
    color: [f32; 4],
  },
  /// Radial gradient fill from a point light
  Radial {
    /// Gradient center X in normalized screen coordinates
    center_x: f32,
    /// Gradient center Y in normalized screen coordinates
    center_y: f32,
    /// Gradient radius where falloff reaches zero
    radius: f32,
    /// RGBA at the gradient center
    inner_color: [f32; 4],
    /// RGBA at the gradient edge (typically alpha 0)
    outer_color: [f32; 4],
  },
}

#[derive(Tsify, Serialize)]
#[tsify(into_wasm_abi)]
#[serde(rename_all = "camelCase")]
pub struct LightContribution {
  /// Screen-space polygon where this light is visible
  pub lit_polygon: Vec<[f32; 2]>,
  pub fill: LightFill,
  /// Gaussian blur radius for lit polygon edge softening
  pub edge_blur_radius: f32,
  pub shadow_layers: Vec<ShadowLayer>,
}

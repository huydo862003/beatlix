use glam::{Vec2, Vec4};

pub struct LightingResult {
  pub surfaces: Vec<SurfaceLightingResult>,
}

pub struct SurfaceLightingResult {
  pub entity_id: String,
  pub lights: Vec<LightContributionResult>,
  pub foreground_cutouts: Vec<Vec<Vec2>>,
  pub ambient: f32,
}

pub struct ShadowLayerResult {
  pub blur: f32,
  pub polygons: Vec<Vec<Vec2>>,
}

pub enum LightFillResult {
  Solid {
    color: Vec4,
  },
  Radial {
    center: Vec2,
    radius: f32,
    inner_color: Vec4,
    outer_color: Vec4,
  },
}

pub struct LightContributionResult {
  pub lit_polygon: Vec<Vec2>,
  pub fill: LightFillResult,
  pub edge_blur_radius: f32,
  pub shadow_layers: Vec<ShadowLayerResult>,
}

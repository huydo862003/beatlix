use serde::Deserialize;
use tsify_next::Tsify;

#[derive(Tsify, Deserialize, Debug, Clone)]
#[tsify(from_wasm_abi)]
#[serde(
  rename_all = "camelCase",
  rename_all_fields = "camelCase",
  tag = "type"
)]
pub enum Shape2D {
  Rect {
    left: f32,
    top: f32,
    width: f32,
    height: f32,
  },
  Polygon {
    points: Vec<[f32; 2]>,
  },
  Circle {
    center_x: f32,
    center_y: f32,
    radius: f32,
  },
  Ellipse {
    center_x: f32,
    center_y: f32,
    radius_x: f32,
    radius_y: f32,
  },
  /// When thickness > 0 tessellates as a ribbon, otherwise as a pie sector
  Arc {
    center_x: f32,
    center_y: f32,
    radius_x: f32,
    radius_y: f32,
    start_angle: f32,
    end_angle: f32,
    #[tsify(optional)]
    #[serde(default)]
    thickness: f32,
  },
  Polyline {
    points: Vec<[f32; 2]>,
    width: f32,
  },
}

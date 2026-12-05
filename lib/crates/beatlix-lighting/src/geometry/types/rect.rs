use glam::Vec2;
use serde::Deserialize;
use tsify_next::Tsify;

#[derive(Tsify, Deserialize, Debug, Clone, Copy)]
#[tsify(from_wasm_abi)]
#[serde(rename_all = "camelCase")]
pub struct Rect2D {
  pub left: f32,
  pub top: f32,
  pub width: f32,
  pub height: f32,
}

impl Rect2D {
  /// Map an entity-local [0,1] point to screen space within these bounds
  #[inline]
  pub fn map_to_screen(self, local: Vec2) -> Vec2 {
    Vec2::new(
      self.left + local.x * self.width,
      self.top + local.y * self.height,
    )
  }

  /// Convert to a clockwise quad polygon
  #[inline]
  pub fn to_quad(self) -> [Vec2; 4] {
    [
      Vec2::new(self.left, self.top),
      Vec2::new(self.left + self.width, self.top),
      Vec2::new(self.left + self.width, self.top + self.height),
      Vec2::new(self.left, self.top + self.height),
    ]
  }
}

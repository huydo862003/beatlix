use glam::Vec3;

/// Half-space defined by dot(normal, point) + offset >= 0
#[derive(Debug, Clone, Copy)]
pub struct HalfSpace3D {
  pub normal: Vec3,
  pub offset: f32,
}

impl HalfSpace3D {
  #[inline]
  pub fn compute_signed_distance(self, point: Vec3) -> f32 {
    self.normal.dot(point) + self.offset
  }
}

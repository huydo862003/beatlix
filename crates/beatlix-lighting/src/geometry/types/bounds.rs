use glam::Vec2;

/// Axis-aligned bounding box in screen space
#[derive(Debug, Clone, Copy)]
pub struct AabbBounds2D {
  pub min_x: f32,
  pub min_y: f32,
  pub max_x: f32,
  pub max_y: f32,
}

impl AabbBounds2D {
  /// Compute the tight AABB enclosing all vertices
  pub fn compute_from_polygon(polygon: &[Vec2]) -> Self {
    let mut min_x = f32::INFINITY;
    let mut min_y = f32::INFINITY;
    let mut max_x = f32::NEG_INFINITY;
    let mut max_y = f32::NEG_INFINITY;

    for vertex in polygon {
      min_x = min_x.min(vertex.x);
      min_y = min_y.min(vertex.y);
      max_x = max_x.max(vertex.x);
      max_y = max_y.max(vertex.y);
    }

    Self {
      min_x,
      min_y,
      max_x,
      max_y,
    }
  }

  /// Test if two AABBs overlap after expanding both by margin
  #[inline]
  pub fn overlaps_padded(&self, other: &Self, margin: f32) -> bool {
    self.max_x + margin >= other.min_x
      && other.max_x + margin >= self.min_x
      && self.max_y + margin >= other.min_y
      && other.max_y + margin >= self.min_y
  }
}

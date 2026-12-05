use glam::Vec2;

pub struct ProjectedPolygon {
  /// Screen-space vertices after projection onto the surface
  pub vertices: Vec<Vec2>,
  /// Mean ray travel distance from blocker to surface, used for blur scaling
  pub average_distance: f32,
}

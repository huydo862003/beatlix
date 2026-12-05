use glam::Vec3;

use crate::component::{ScreenBoundsComponent, SurfaceComponent};

/// 3D light-receiving plane (X right, Y down, Z into room toward viewer)
#[derive(Debug, Clone, Copy)]
pub struct SurfacePlane {
  /// Screen-space left edge of the surface bounds
  pub left: f32,
  /// Screen-space top edge of the surface bounds
  pub top: f32,
  /// Screen-space vertical extent
  pub height: f32,
  /// Z depth at the wall-facing edge of the surface
  pub depth_near: f32,
  /// Z depth at the viewer-facing edge (equals depth_near for flat surfaces)
  pub depth_far: f32,
  /// Unit outward normal, used for Lambert shading and ray-plane intersection
  pub normal: Vec3,
}

impl SurfacePlane {
  /// Build a plane from ECS components
  #[inline]
  pub fn from_components(surface: &SurfaceComponent, bound: &ScreenBoundsComponent) -> Self {
    Self {
      left: bound.rect.left,
      top: bound.rect.top,
      height: bound.rect.height,
      depth_near: bound.depth,
      depth_far: bound.effective_depth_far(),
      normal: surface.normal.normalize_or_zero(),
    }
  }
}

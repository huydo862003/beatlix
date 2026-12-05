use glam::{Vec2, Vec3, Vec4};

use crate::geometry::Rect2D;

/// Groups ECS archetype rows that originated from the same scene entity
#[ecs_macros::component]
#[derive(Debug, Clone, Copy)]
pub struct SceneEntityIdComponent {
  pub index: u32,
}

#[ecs_macros::component]
#[derive(Debug, Clone, Copy)]
pub struct ScreenBoundsComponent {
  /// 2D screen-space rectangle in normalized [0,1] coordinates
  pub rect: Rect2D,
  /// Near depth along the Z axis (0 = wall plane, positive = toward viewer)
  pub depth: f32,
  /// Far depth for entities with volume; 0.0 means uniform depth
  pub depth_far: f32,
}

impl ScreenBoundsComponent {
  /// Clamp depth_far to at least the near depth
  #[inline]
  pub fn effective_depth_far(&self) -> f32 {
    if self.depth_far > self.depth {
      self.depth_far
    } else {
      self.depth
    }
  }

  /// Convert to a clockwise quad polygon in screen space
  #[inline]
  pub fn to_quad(&self) -> Vec<Vec2> {
    self.rect.to_quad().to_vec()
  }
}

#[ecs_macros::component]
#[derive(Debug, Clone, Copy)]
pub struct DirectionalEmitterComponent {
  /// Unit direction the light travels (world space, toward surfaces)
  pub direction: Vec3,
  /// RGBA light color
  pub color: Vec4,
  /// Luminous power scalar applied to the Lambert term
  pub intensity: f32,
  /// Penumbra spread factor: higher values produce softer shadow edges
  pub softness: f32,
}

#[ecs_macros::component]
#[derive(Debug, Clone, Copy)]
pub struct PointEmitterComponent {
  /// RGBA light color
  pub color: Vec4,
  /// Luminous power scalar at the light center
  pub intensity: f32,
  /// Maximum influence distance; falloff reaches zero at this radius
  pub radius: f32,
  /// Penumbra spread factor: higher values produce softer shadow edges
  pub softness: f32,
}

/// References tessellated blocker polygons in the world polygon pool
#[ecs_macros::component]
#[derive(Debug, Clone, Copy)]
pub struct OpaqueComponent {
  pub polygon_start: u32,
  pub polygon_count: u32,
}

#[ecs_macros::component]
#[derive(Debug, Clone, Copy)]
pub struct SurfaceComponent {
  /// Outward-facing surface normal (world space, used for Lambert shading)
  pub normal: Vec3,
  /// Fraction of incoming light reflected (0 = absorbs all, 1 = perfect mirror)
  pub base_reflectance: f32,
  /// u32::MAX means use bounds quad
  pub shape_index: u32,
}

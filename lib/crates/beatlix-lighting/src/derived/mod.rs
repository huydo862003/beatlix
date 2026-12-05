use std::collections::BTreeMap;

pub mod types;

use ecs::EcsWorld;
use glam::{Vec2, Vec3, Vec4};

use crate::archetype::{
  EmitterArchetype, OpaqueArchetype, PointEmitterArchetype, SurfaceArchetype,
};
use crate::component::{
  DirectionalEmitterComponent, OpaqueComponent, PointEmitterComponent, SceneEntityIdComponent,
  ScreenBoundsComponent, SurfaceComponent,
};
use crate::geometry::clip::clip_polygon_to_bounds;
use crate::geometry::project::{
  project_polygon, project_polygon_from_point, project_world_point, project_world_polygon,
  unproject_screen_point,
};
use crate::geometry::{AabbBounds2D, CameraConfig, SurfacePlane};
use crate::world::LightWorld;
use types::{
  LightContributionResult, LightFillResult, LightingResult, ShadowLayerResult,
  SurfaceLightingResult,
};

const MAX_BLUR_RADIUS: f32 = 0.05;
const BLUR_BUCKET_STEP: f32 = 0.002;

struct Blocker<'a> {
  entity_index: u32,
  vertices: &'a [Vec2],
  depth: f32,
  slab_quad: Option<[Vec3; 4]>,
}

struct SurfaceContext<'a> {
  scene_entity_index: u32,
  surface: &'a SurfaceComponent,
  bound: &'a ScreenBoundsComponent,
  plane: SurfacePlane,
  polygon: Vec<Vec2>,
  blockers: &'a [Blocker<'a>],
  camera: CameraConfig,
}

struct ShadowCollector<'a> {
  lit_bounds: AabbBounds2D,
  edge_blur_radius: f32,
  surface_polygon: &'a [Vec2],
  buckets: BTreeMap<u32, Vec<Vec<Vec2>>>,
}

impl<'a> ShadowCollector<'a> {
  fn new(lit_polygon: &[Vec2], edge_blur_radius: f32, surface_polygon: &'a [Vec2]) -> Self {
    Self {
      lit_bounds: AabbBounds2D::compute_from_polygon(lit_polygon),
      edge_blur_radius,
      surface_polygon,
      buckets: BTreeMap::new(),
    }
  }

  /// Clip a projected shadow to the surface and bucket by blur radius
  fn push(&mut self, projected_vertices: &[Vec2], avg_distance: f32, softness: f32) {
    let blur = (avg_distance * softness).clamp(0.0, MAX_BLUR_RADIUS);
    let margin = (self.edge_blur_radius + blur) * 3.0;
    let shadow_bounds = AabbBounds2D::compute_from_polygon(projected_vertices);

    // Keep shadows within blur reach of the lit polygon so adjacent walls seal blurred edges
    if !shadow_bounds.overlaps_padded(&self.lit_bounds, margin) {
      return;
    }

    let clipped_to_surface = clip_polygon_to_bounds(projected_vertices, self.surface_polygon);
    if clipped_to_surface.len() < 3 {
      return;
    }

    let bucket = (blur / BLUR_BUCKET_STEP).round() as u32;
    let flat = clipped_to_surface;
    self.buckets.entry(bucket).or_default().push(flat);
  }

  /// Drain buckets into sorted shadow layers
  fn into_layers(self) -> Vec<ShadowLayerResult> {
    self
      .buckets
      .into_iter()
      .map(|(bucket, polygons)| ShadowLayerResult {
        blur: bucket as f32 * BLUR_BUCKET_STEP,
        polygons,
      })
      .collect()
  }
}

/// Accumulate directional and point light contributions with shadows for every surface
pub fn compute_lighting(world: &LightWorld, ambient: f32, camera: CameraConfig) -> LightingResult {
  let dir_emitters = world
    .component_slice::<EmitterArchetype, DirectionalEmitterComponent>()
    .unwrap_or(&[]);
  let dir_bounds = world
    .component_slice::<EmitterArchetype, ScreenBoundsComponent>()
    .unwrap_or(&[]);

  let point_ids = world
    .component_slice::<PointEmitterArchetype, SceneEntityIdComponent>()
    .unwrap_or(&[]);
  let point_emitters = world
    .component_slice::<PointEmitterArchetype, PointEmitterComponent>()
    .unwrap_or(&[]);
  let point_bounds = world
    .component_slice::<PointEmitterArchetype, ScreenBoundsComponent>()
    .unwrap_or(&[]);

  let opaque_ids = world
    .component_slice::<OpaqueArchetype, SceneEntityIdComponent>()
    .unwrap_or(&[]);
  let opaque_components = world
    .component_slice::<OpaqueArchetype, OpaqueComponent>()
    .unwrap_or(&[]);
  let opaque_bounds = world
    .component_slice::<OpaqueArchetype, ScreenBoundsComponent>()
    .unwrap_or(&[]);

  let surface_ids = world
    .component_slice::<SurfaceArchetype, SceneEntityIdComponent>()
    .unwrap_or(&[]);
  let surfaces = world
    .component_slice::<SurfaceArchetype, SurfaceComponent>()
    .unwrap_or(&[]);
  let surface_bounds = world
    .component_slice::<SurfaceArchetype, ScreenBoundsComponent>()
    .unwrap_or(&[]);

  let blockers = collect_blockers(opaque_ids, opaque_bounds, opaque_components, world);
  let mut surface_results = Vec::new();

  for (surface_index, ((surface_id, surface), bound)) in surface_ids
    .iter()
    .zip(surfaces.iter())
    .zip(surface_bounds.iter())
    .enumerate()
  {
    let polygon = world
      .get_surface_polygon(surface.shape_index)
      .map(Vec::from)
      .unwrap_or_else(|| bound.to_quad());

    let context = SurfaceContext {
      scene_entity_index: surface_id.index,
      surface,
      bound,
      plane: SurfacePlane::from_components(surface, bound),
      polygon,
      blockers: &blockers,
      camera,
    };

    let mut lights = compute_directional_lights(&context, dir_emitters, dir_bounds);
    lights.extend(compute_point_lights(
      &context,
      point_ids,
      point_emitters,
      point_bounds,
    ));

    let entity_id = world
      .entity_ids
      .get(surface_id.index as usize)
      .cloned()
      .unwrap_or_else(|| format!("surface-{surface_index}"));

    let foreground_cutouts = collect_foreground_cutouts(&context);

    surface_results.push(SurfaceLightingResult {
      entity_id,
      lights,
      foreground_cutouts,
      ambient,
    });
  }

  LightingResult {
    surfaces: surface_results,
  }
}

/// Flatten all opaque entities into blocker polygons with depth-slab quads for thick blockers
fn collect_blockers<'a>(
  opaque_ids: &[SceneEntityIdComponent],
  opaque_bounds: &[ScreenBoundsComponent],
  opaque_components: &[OpaqueComponent],
  world: &'a LightWorld,
) -> Vec<Blocker<'a>> {
  let mut blockers = Vec::new();

  for (index, opaque) in opaque_components.iter().enumerate() {
    let entity_index = opaque_ids[index].index;
    let bound = opaque_bounds[index];
    let depth = bound.depth;
    let depth_far = bound.effective_depth_far();
    let slab_quad = if depth_far > depth + 1e-5 {
      let left = bound.rect.left;
      let right = bound.rect.left + bound.rect.width;
      let top = bound.rect.top;
      Some([
        Vec3::new(left, top, depth),
        Vec3::new(right, top, depth),
        Vec3::new(right, top, depth_far),
        Vec3::new(left, top, depth_far),
      ])
    } else {
      None
    };

    let polygons = world.get_blocker_polygons(opaque.polygon_start, opaque.polygon_count);
    for (polygon_index, vertices) in polygons.iter().enumerate() {
      blockers.push(Blocker {
        entity_index,
        vertices,
        depth,
        slab_quad: if polygon_index == 0 { slab_quad } else { None },
      });
    }
  }

  blockers
}

/// Project each directional emitter's aperture onto the surface and cast blocker shadows
fn compute_directional_lights(
  context: &SurfaceContext<'_>,
  emitters: &[DirectionalEmitterComponent],
  emitter_bounds: &[ScreenBoundsComponent],
) -> Vec<LightContributionResult> {
  let mut lights = Vec::new();

  for (emitter_index, emitter) in emitters.iter().enumerate() {
    let direction = emitter.direction.normalize_or_zero();
    let lambert = context.plane.normal.dot(-direction).max(0.0);
    let intensity = emitter.intensity * lambert * context.surface.base_reflectance;

    if intensity < 0.001 {
      continue;
    }

    let emitter_bound = emitter_bounds.get(emitter_index);
    let has_aperture = emitter_bound
      .map(|bound| bound.rect.width > 0.0 && bound.rect.height > 0.0)
      .unwrap_or(false);

    let (lit_polygon, edge_blur_radius) = if has_aperture {
      let aperture_bound = emitter_bound.unwrap();
      let aperture = aperture_bound.to_quad();
      let Some(projected) = project_polygon(
        &aperture,
        aperture_bound.depth,
        &context.plane,
        direction,
        context.camera,
      ) else {
        continue;
      };
      let clipped = clip_polygon_to_bounds(&projected.vertices, &context.polygon);
      let blur = (projected.average_distance * emitter.softness * 0.5).clamp(0.0, MAX_BLUR_RADIUS);
      (clipped, blur)
    } else {
      (context.polygon.clone(), 0.0)
    };

    if lit_polygon.len() < 3 {
      continue;
    }

    let mut shadows = ShadowCollector::new(&lit_polygon, edge_blur_radius, &context.polygon);

    for blocker in context.blockers {
      if blocker.entity_index == context.scene_entity_index {
        continue;
      }

      if let Some(projected) = project_polygon(
        blocker.vertices,
        blocker.depth,
        &context.plane,
        direction,
        context.camera,
      ) {
        shadows.push(
          &projected.vertices,
          projected.average_distance,
          emitter.softness,
        );
      }

      if let Some(slab) = blocker.slab_quad
        && let Some(projected) =
          project_world_polygon(&slab, &context.plane, direction, context.camera)
      {
        shadows.push(
          &projected.vertices,
          projected.average_distance,
          emitter.softness,
        );
      }
    }

    let alpha = (emitter.color.w * intensity).clamp(0.0, 1.0);

    lights.push(LightContributionResult {
      lit_polygon,
      fill: LightFillResult::Solid {
        color: Vec4::new(emitter.color.x, emitter.color.y, emitter.color.z, alpha),
      },
      edge_blur_radius,
      shadow_layers: shadows.into_layers(),
    });
  }

  lights
}

/// Compute radial falloff from each point emitter onto the surface with blocker shadows
fn compute_point_lights(
  context: &SurfaceContext<'_>,
  emitter_ids: &[SceneEntityIdComponent],
  emitters: &[PointEmitterComponent],
  emitter_bounds: &[ScreenBoundsComponent],
) -> Vec<LightContributionResult> {
  let origin = Vec3::new(
    context.plane.left,
    context.plane.top,
    context.plane.depth_near,
  );
  let mut lights = Vec::new();

  for (emitter_index, emitter) in emitters.iter().enumerate() {
    if emitter.radius <= 1e-4 || emitter.intensity < 0.001 {
      continue;
    }

    let bound = emitter_bounds[emitter_index];
    let center_screen = Vec2::new(
      bound.rect.left + bound.rect.width * 0.5,
      bound.rect.top + bound.rect.height * 0.5,
    );
    let light_position = unproject_screen_point(center_screen, bound.depth, context.camera);

    let perpendicular_distance = (light_position - origin).dot(context.plane.normal);
    if perpendicular_distance <= 1e-4 || perpendicular_distance >= emitter.radius {
      continue;
    }

    let closest_on_plane = light_position - context.plane.normal * perpendicular_distance;
    let Some(projected_center) =
      project_world_point(closest_on_plane, &context.plane, context.camera)
    else {
      continue;
    };

    let falloff = (1.0 - perpendicular_distance / emitter.radius).powi(2);
    let effective_intensity = emitter.intensity * falloff * context.surface.base_reflectance;
    if effective_intensity < 0.001 {
      continue;
    }

    let plane_radius = (emitter.radius * emitter.radius
      - perpendicular_distance * perpendicular_distance)
      .max(0.0)
      .sqrt();

    let mut shadows = ShadowCollector::new(&context.polygon, 0.0, &context.polygon);

    for blocker in context.blockers {
      if blocker.entity_index == context.scene_entity_index
        || blocker.entity_index == emitter_ids[emitter_index].index
      {
        continue;
      }

      if let Some(projected) = project_polygon_from_point(
        blocker.vertices,
        blocker.depth,
        &context.plane,
        light_position,
        context.camera,
      ) {
        shadows.push(
          &projected.vertices,
          projected.average_distance,
          emitter.softness,
        );
      }
    }

    let alpha = (emitter.color.w * effective_intensity).clamp(0.0, 1.0);
    let rgb = emitter.color.truncate();

    lights.push(LightContributionResult {
      lit_polygon: context.polygon.clone(),
      fill: LightFillResult::Radial {
        center: projected_center,
        radius: plane_radius,
        inner_color: rgb.extend(alpha),
        outer_color: rgb.extend(0.0),
      },
      edge_blur_radius: 0.0,
      shadow_layers: shadows.into_layers(),
    });
  }

  lights
}

/// Collect blocker polygons closer to the camera than this surface for foreground masking
fn collect_foreground_cutouts(context: &SurfaceContext<'_>) -> Vec<Vec<Vec2>> {
  let mut cutouts = Vec::new();

  for blocker in context.blockers {
    if blocker.entity_index == context.scene_entity_index
      || blocker.depth <= context.bound.depth + 1e-5
    {
      continue;
    }

    let overlap = clip_polygon_to_bounds(blocker.vertices, &context.polygon);
    if overlap.len() >= 3 {
      cutouts.push(overlap);
    }
  }

  cutouts
}

#[cfg(test)]
mod tests {
  use super::*;
  use crate::geometry::{Rect2D, Shape2D};
  use crate::wasm::input::{
    EmitterConfig, OpaqueConfig, SceneEntity, SceneInput, SurfaceConfig, populate_world,
  };

  #[test]
  fn plant_casts_shadow_onto_both_windowsill_and_floor_without_sill_self_shadow() {
    let scene = SceneInput {
      ambient: 0.03,
      camera: Some(CameraConfig {
        vanishing_point: [0.5, 0.1],
        focal_depth: 1.5,
      }),
      entities: vec![
        SceneEntity {
          id: "moon".to_string(),
          bounds: Rect2D {
            left: 0.13,
            top: 0.0,
            width: 0.74,
            height: 0.44,
          },
          depth: 0.0,
          depth_far: None,
          emitter: Some(EmitterConfig::Directional {
            direction: [-0.3, 0.8, 0.4],
            color: [0.93, 0.85, 0.64, 1.0],
            intensity: 0.25,
            softness: 0.025,
          }),
          opaque: None,
          surface: None,
        },
        SceneEntity {
          id: "window-sill".to_string(),
          bounds: Rect2D {
            left: 0.13,
            top: 0.43,
            width: 0.74,
            height: 0.04,
          },
          depth: 0.0,
          depth_far: Some(0.09),
          emitter: None,
          opaque: Some(OpaqueConfig::default()),
          surface: Some(SurfaceConfig {
            normal: [0.0, -1.0, 0.0],
            base_reflectance: 0.45,
            shape: Some(Shape2D::Polygon {
              points: vec![[0.0, 0.0], [1.0, 0.0], [1.04, 0.53], [-0.04, 0.53]],
            }),
          }),
        },
        SceneEntity {
          id: "plant".to_string(),
          bounds: Rect2D {
            left: 0.22,
            top: 0.24,
            width: 0.08,
            height: 0.20,
          },
          depth: 0.07,
          depth_far: None,
          emitter: None,
          opaque: Some(OpaqueConfig {
            shapes: vec![
              Shape2D::Circle {
                center_x: 0.5,
                center_y: 0.4,
                radius: 0.35,
              },
              Shape2D::Rect {
                left: 0.3,
                top: 0.7,
                width: 0.4,
                height: 0.3,
              },
            ],
            holes: vec![],
            extend_margin: 0.0,
          }),
          surface: None,
        },
        SceneEntity {
          id: "floor".to_string(),
          bounds: Rect2D {
            left: 0.0,
            top: 0.63,
            width: 1.0,
            height: 0.37,
          },
          depth: 0.0,
          depth_far: Some(0.6),
          emitter: None,
          opaque: None,
          surface: Some(SurfaceConfig {
            normal: [0.0, -1.0, 0.0],
            base_reflectance: 0.6,
            shape: None,
          }),
        },
      ],
    };

    let mut world = LightWorld::new();
    populate_world(&mut world, &scene);
    let camera = scene.camera.unwrap_or_default();
    let output = compute_lighting(&world, scene.ambient, camera);

    assert_eq!(output.surfaces.len(), 2);

    let sill_light = &output.surfaces[0].lights[0];
    let sill_shadows: usize = sill_light
      .shadow_layers
      .iter()
      .map(|layer| layer.polygons.len())
      .sum();
    assert!(sill_shadows >= 1);
    assert_eq!(output.surfaces[0].foreground_cutouts.len(), 1);
    assert!(output.surfaces[1].foreground_cutouts.is_empty());

    let floor_light = &output.surfaces[1].lights[0];
    let floor_shadows: usize = floor_light
      .shadow_layers
      .iter()
      .map(|layer| layer.polygons.len())
      .sum();
    assert!(floor_shadows >= 2);
  }

  #[test]
  fn lit_candle_point_light_emits_radial_fill_on_wall() {
    let scene = SceneInput {
      ambient: 0.03,
      camera: Some(CameraConfig::default()),
      entities: vec![
        SceneEntity {
          id: "candle".to_string(),
          bounds: Rect2D {
            left: 0.42,
            top: 0.30,
            width: 0.04,
            height: 0.14,
          },
          depth: 0.07,
          depth_far: None,
          emitter: Some(EmitterConfig::Point {
            color: [1.0, 0.78, 0.42, 1.0],
            intensity: 0.35,
            radius: 0.35,
            softness: 0.04,
          }),
          opaque: Some(OpaqueConfig::default()),
          surface: None,
        },
        SceneEntity {
          id: "wall".to_string(),
          bounds: Rect2D {
            left: 0.0,
            top: 0.0,
            width: 1.0,
            height: 0.63,
          },
          depth: 0.0,
          depth_far: None,
          emitter: None,
          opaque: None,
          surface: Some(SurfaceConfig {
            normal: [0.0, 0.0, 1.0],
            base_reflectance: 0.5,
            shape: None,
          }),
        },
      ],
    };

    let mut world = LightWorld::new();
    populate_world(&mut world, &scene);
    let camera = scene.camera.unwrap_or_default();
    let output = compute_lighting(&world, scene.ambient, camera);

    assert_eq!(output.surfaces.len(), 1);
    assert_eq!(output.surfaces[0].lights.len(), 1);
    assert!(matches!(
      output.surfaces[0].lights[0].fill,
      LightFillResult::Radial { .. }
    ));
  }
}

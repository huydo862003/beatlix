use glam::{Vec2, Vec3};

use super::{CameraConfig, HalfSpace3D, ProjectedPolygon, SurfacePlane};

const NEAR_PLANE_MARGIN: f32 = 0.05;

/// Convert normalized screen coordinates + depth to 3D world position
#[inline]
pub fn unproject_screen_point(screen: Vec2, depth: f32, camera: CameraConfig) -> Vec3 {
  if camera.focal_depth > 1e-4 {
    // Perspective: scale screen offset from vanishing point by inverse depth ratio
    let vanish_x = camera.vanishing_point[0];
    let vanish_y = camera.vanishing_point[1];
    let inversion_scale = (camera.focal_depth - depth) / camera.focal_depth;
    Vec3::new(
      vanish_x + (screen.x - vanish_x) * inversion_scale,
      vanish_y + (screen.y - vanish_y) * inversion_scale,
      depth,
    )
  } else {
    // Orthographic: screen coordinates map directly to world XY
    Vec3::new(screen.x, screen.y, depth)
  }
}

/// Falls back to orthographic when camera.focal_depth <= 0
#[inline]
pub fn project_world_point(
  hit: Vec3,
  surface: &SurfacePlane,
  camera: CameraConfig,
) -> Option<Vec2> {
  if camera.focal_depth > 1e-4 {
    // Perspective: divide world offset from vanishing point by depth ratio
    let z_camera = camera.focal_depth;
    if hit.z >= z_camera - NEAR_PLANE_MARGIN {
      return None;
    }
    let vanish_x = camera.vanishing_point[0];
    let vanish_y = camera.vanishing_point[1];
    let scale = z_camera / (z_camera - hit.z);
    Some(Vec2::new(
      vanish_x + (hit.x - vanish_x) * scale,
      vanish_y + (hit.y - vanish_y) * scale,
    ))
  } else {
    // Orthographic: project along the surface vertical axis
    let normal = surface.normal.normalize_or_zero();
    let origin = Vec3::new(surface.left, surface.top, surface.depth_near);

    // Derive the vertical axis from depth span and surface normal tilt
    let depth_span = surface.depth_far - surface.depth_near;
    let vertical_axis = if depth_span.abs() > 1e-6 && normal.y.abs() > 1e-6 {
      let vertical_offset = -depth_span * normal.z / normal.y;
      Vec3::new(0.0, vertical_offset, depth_span)
    } else {
      Vec3::new(0.0, surface.height, 0.0)
    };
    let axis_length_squared = vertical_axis.length_squared();
    if axis_length_squared < 1e-10 {
      return None;
    }

    // Project hit point onto the vertical axis to get screen Y
    let relative_distance = hit - origin;
    let projection = relative_distance.dot(vertical_axis) / axis_length_squared;
    Some(Vec2::new(hit.x, surface.top + projection * surface.height))
  }
}

/// Project a screen-space blocker polygon along a directional light onto a surface
pub fn project_polygon(
  polygon: &[Vec2],
  blocker_depth: f32,
  surface: &SurfacePlane,
  light_direction: Vec3,
  camera: CameraConfig,
) -> Option<ProjectedPolygon> {
  if polygon.len() < 3 {
    return None;
  }

  // Unproject 2D screen vertices to 3D at the blocker's depth
  let world_polygon: Vec<Vec3> = polygon
    .iter()
    .map(|vertex| unproject_screen_point(*vertex, blocker_depth, camera))
    .collect();

  project_world_polygon(&world_polygon, surface, light_direction, camera)
}

/// Project a 3D polygon along a directional light onto a surface (direction dot normal must be < 0)
pub fn project_world_polygon(
  world_poly: &[Vec3],
  surface: &SurfacePlane,
  light_direction: Vec3,
  camera: CameraConfig,
) -> Option<ProjectedPolygon> {
  if world_poly.len() < 3 {
    return None;
  }

  // Normalize inputs and validate light faces the surface
  let normal = surface.normal.normalize_or_zero();
  let direction = light_direction.normalize_or_zero();
  if normal.length_squared() < 1e-6 || direction.length_squared() < 1e-6 {
    return None;
  }
  let denominator = direction.dot(normal);
  if denominator >= -1e-6 {
    return None;
  }

  let origin = Vec3::new(surface.left, surface.top, surface.depth_near);
  let origin_dot_normal = origin.dot(normal);

  // Clip to the lit side of the surface plane (ray_param >= 0)
  let surface_half_space = HalfSpace3D {
    normal,
    offset: -origin_dot_normal,
  };
  let mut clipped = clip_half_space_3d(world_poly, surface_half_space);
  if clipped.len() < 3 {
    return None;
  }

  // Clip so projected hit Z stays in front of the camera near plane
  if camera.focal_depth > 1e-4 {
    let z_limit = camera.focal_depth - NEAR_PLANE_MARGIN;
    let dz_ratio = direction.z / denominator;
    let near_half_space = HalfSpace3D {
      normal: Vec3::new(0.0, 0.0, -1.0) + normal * dz_ratio,
      offset: z_limit - dz_ratio * origin_dot_normal,
    };
    clipped = clip_half_space_3d(&clipped, near_half_space);
    if clipped.len() < 3 {
      return None;
    }
  }

  // March each clipped vertex along the light direction onto the surface and project to screen
  let inversion_denominator = 1.0 / denominator;
  let mut vertices = Vec::with_capacity(clipped.len());
  let mut sum_ray_param = 0.0_f32;
  let mut max_ray_param = 0.0_f32;

  for point in clipped {
    let ray_param = ((origin - point).dot(normal) * inversion_denominator).max(0.0);
    max_ray_param = max_ray_param.max(ray_param);
    let hit = point + direction * ray_param;
    let screen = project_world_point(hit, surface, camera)?;
    vertices.push(screen);
    sum_ray_param += ray_param;
  }

  if max_ray_param <= 1e-5 {
    return None;
  }

  let average_distance = sum_ray_param / vertices.len() as f32;
  Some(ProjectedPolygon {
    vertices,
    average_distance,
  })
}

/// Project a screen-space blocker polygon from a point light onto a surface (blocker must be between light and surface)
pub fn project_polygon_from_point(
  polygon: &[Vec2],
  blocker_depth: f32,
  surface: &SurfacePlane,
  light_position: Vec3,
  camera: CameraConfig,
) -> Option<ProjectedPolygon> {
  if polygon.len() < 3 {
    return None;
  }

  // Validate surface normal and compute light height above surface
  let normal = surface.normal.normalize_or_zero();
  if normal.length_squared() < 1e-6 {
    return None;
  }
  let origin = Vec3::new(surface.left, surface.top, surface.depth_near);
  let origin_dot_normal = origin.dot(normal);
  let light_height = (light_position - origin).dot(normal);
  if light_height <= 1e-5 {
    return None;
  }

  // Unproject 2D screen vertices to 3D at the blocker's depth
  let world_polygon: Vec<Vec3> = polygon
    .iter()
    .map(|vertex| unproject_screen_point(*vertex, blocker_depth, camera))
    .collect();

  // Clip blocker to the lit side of the surface
  let above_surface = HalfSpace3D {
    normal,
    offset: -origin_dot_normal,
  };
  let mut clipped = clip_half_space_3d(&world_polygon, above_surface);
  if clipped.len() < 3 {
    return None;
  }

  // Clip blocker below the light so it sits between light and surface
  let below_light = HalfSpace3D {
    normal: -normal,
    offset: light_position.dot(normal) - 1e-4,
  };
  clipped = clip_half_space_3d(&clipped, below_light);
  if clipped.len() < 3 {
    return None;
  }

  // Cast a ray from the light through each clipped vertex onto the surface and project to screen
  let mut vertices = Vec::with_capacity(clipped.len());
  let mut sum_distance = 0.0_f32;
  let mut max_distance = 0.0_f32;

  for point in clipped {
    let ray_direction = point - light_position;
    let denominator = ray_direction.dot(normal);
    if denominator >= -1e-6 {
      return None;
    }
    let ray_param = -light_height / denominator;
    if ray_param < 1.0 - 1e-4 {
      continue;
    }
    let hit = light_position + ray_direction * ray_param;
    let screen = project_world_point(hit, surface, camera)?;
    let distance = (hit - point).length();
    max_distance = max_distance.max(distance);
    sum_distance += distance;
    vertices.push(screen);
  }

  if vertices.len() < 3 || max_distance <= 1e-5 {
    return None;
  }

  let average_distance = sum_distance / vertices.len() as f32;
  Some(ProjectedPolygon {
    vertices,
    average_distance,
  })
}

/// Clip a 3D polygon, keeping vertices where half_space.compute_signed_distance(point) >= 0
#[inline]
fn clip_half_space_3d(polygon: &[Vec3], half_space: HalfSpace3D) -> Vec<Vec3> {
  let mut output = Vec::with_capacity(polygon.len() + 1);

  // Walk each edge, emitting vertices and interpolated crossings
  let mut previous = *polygon.last().unwrap();
  let mut value_previous = half_space.compute_signed_distance(previous);

  for &current in polygon {
    let value_current = half_space.compute_signed_distance(current);

    if value_current >= 0.0 {
      // Entering: emit interpolated crossing then current vertex
      if value_previous < 0.0 {
        let alpha = -value_previous / (value_current - value_previous);
        output.push(previous.lerp(current, alpha));
      }
      output.push(current);
    } else if value_previous >= 0.0 {
      // Leaving: emit interpolated crossing only
      let alpha = value_previous / (value_previous - value_current);
      output.push(previous.lerp(current, alpha));
    }

    previous = current;
    value_previous = value_current;
  }

  output
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn perspective_floor_widens_toward_bottom_and_places_sill_near_wall() {
    let floor = SurfacePlane {
      left: 0.0,
      top: 0.63,
      height: 0.37,
      depth_near: 0.0,
      depth_far: 0.6,
      normal: Vec3::new(0.0, -1.0, 0.0),
    };
    let camera = CameraConfig {
      vanishing_point: [0.5, 0.075],
      focal_depth: 1.5,
    };
    let light_dir = Vec3::new(-0.3, 0.8, 0.4).normalize();

    let window = vec![
      Vec2::new(0.2, 0.0),
      Vec2::new(0.8, 0.0),
      Vec2::new(0.8, 0.44),
      Vec2::new(0.2, 0.44),
    ];

    let projected = project_polygon(&window, 0.0, &floor, light_dir, camera).unwrap();
    let far_left = projected.vertices[0];
    let far_right = projected.vertices[1];
    let near_right = projected.vertices[2];
    let near_left = projected.vertices[3];

    assert!(near_left.y < far_left.y);

    let near_width = (near_right.x - near_left.x).abs();
    let far_width = (far_right.x - far_left.x).abs();
    assert!(far_width > near_width);
  }

  #[test]
  fn point_light_casts_shadow_away_from_light_source() {
    let floor = SurfacePlane {
      left: 0.0,
      top: 0.6,
      height: 0.4,
      depth_near: 0.0,
      depth_far: 0.6,
      normal: Vec3::new(0.0, -1.0, 0.0),
    };
    let camera = CameraConfig::default();
    let light_position = Vec3::new(0.5, 0.3, 0.05);

    let blocker = vec![
      Vec2::new(0.3, 0.4),
      Vec2::new(0.35, 0.4),
      Vec2::new(0.35, 0.55),
      Vec2::new(0.3, 0.55),
    ];

    let projected =
      project_polygon_from_point(&blocker, 0.05, &floor, light_position, camera).unwrap();
    assert!(projected.vertices.len() >= 3);
    let min_x = projected
      .vertices
      .iter()
      .map(|vertex| vertex.x)
      .fold(f32::INFINITY, f32::min);
    assert!(min_x < 0.3);
  }

  #[test]
  fn orthographic_vertical_surface_projects_with_uniform_offset() {
    let wall = SurfacePlane {
      left: 0.0,
      top: 0.0,
      height: 1.0,
      depth_near: 0.5,
      depth_far: 0.5,
      normal: Vec3::new(0.0, 0.0, -1.0),
    };
    let ortho = CameraConfig {
      vanishing_point: [0.5, 0.5],
      focal_depth: 0.0,
    };

    let light_dir = Vec3::new(-0.3, 0.4, 0.5).normalize();
    let blocker = vec![
      Vec2::new(0.4, 0.2),
      Vec2::new(0.6, 0.2),
      Vec2::new(0.6, 0.4),
      Vec2::new(0.4, 0.4),
    ];

    let projected = project_polygon(&blocker, 0.0, &wall, light_dir, ortho).unwrap();
    let expected_t = 0.5 / light_dir.z;
    assert!((projected.vertices[0].x - (0.4 + light_dir.x * expected_t)).abs() < 1e-5);
    assert!((projected.vertices[0].y - (0.2 + light_dir.y * expected_t)).abs() < 1e-5);
  }
}

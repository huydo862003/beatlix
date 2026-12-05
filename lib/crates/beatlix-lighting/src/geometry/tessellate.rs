use std::f32::consts::TAU;

use glam::Vec2;

use super::Shape2D;

const CIRCLE_SEGMENTS: usize = 20;
const MIN_ARC_SEGMENTS: usize = 6;
const MAX_ARC_SEGMENTS: usize = 24;

struct ArcSpec {
  center_x: f32,
  center_y: f32,
  radius_x: f32,
  radius_y: f32,
  start_angle: f32,
  end_angle: f32,
  thickness: f32,
}

/// Tessellate a Shape2D into polygons in entity-local [0,1] coordinates
pub fn tessellate_shape(shape: &Shape2D) -> Vec<Vec<Vec2>> {
  match shape {
    Shape2D::Rect {
      left,
      top,
      width,
      height,
    } => {
      if *width <= 0.0 || *height <= 0.0 {
        return Vec::new();
      }
      vec![vec![
        Vec2::new(*left, *top),
        Vec2::new(*left + *width, *top),
        Vec2::new(*left + *width, *top + *height),
        Vec2::new(*left, *top + *height),
      ]]
    }

    Shape2D::Polygon { points } => {
      if points.len() < 3 {
        return Vec::new();
      }
      vec![
        points
          .iter()
          .map(|point| Vec2::new(point[0], point[1]))
          .collect(),
      ]
    }

    Shape2D::Circle {
      center_x,
      center_y,
      radius,
    } => {
      if *radius <= 0.0 {
        return Vec::new();
      }
      vec![tessellate_ellipse(*center_x, *center_y, *radius, *radius)]
    }

    Shape2D::Ellipse {
      center_x,
      center_y,
      radius_x,
      radius_y,
    } => {
      if *radius_x <= 0.0 || *radius_y <= 0.0 {
        return Vec::new();
      }
      vec![tessellate_ellipse(
        *center_x, *center_y, *radius_x, *radius_y,
      )]
    }

    Shape2D::Arc {
      center_x,
      center_y,
      radius_x,
      radius_y,
      start_angle,
      end_angle,
      thickness,
    } => {
      if *radius_x <= 0.0 || *radius_y <= 0.0 || (*end_angle - *start_angle).abs() < 1e-4 {
        return Vec::new();
      }
      let spec = ArcSpec {
        center_x: *center_x,
        center_y: *center_y,
        radius_x: *radius_x,
        radius_y: *radius_y,
        start_angle: *start_angle,
        end_angle: *end_angle,
        thickness: *thickness,
      };
      let polygon = tessellate_arc(&spec);
      if polygon.len() >= 3 {
        vec![polygon]
      } else {
        Vec::new()
      }
    }

    Shape2D::Polyline { points, width } => {
      if points.len() < 2 || *width <= 0.0 {
        return Vec::new();
      }
      let local_points: Vec<Vec2> = points
        .iter()
        .map(|point| Vec2::new(point[0], point[1]))
        .collect();
      let half_width = *width * 0.5;
      if half_width <= 1e-6 {
        return Vec::new();
      }
      tessellate_polyline_segments(&local_points, half_width)
    }
  }
}

/// Sample points uniformly around an ellipse
fn tessellate_ellipse(center_x: f32, center_y: f32, radius_x: f32, radius_y: f32) -> Vec<Vec2> {
  let mut vertices = Vec::with_capacity(CIRCLE_SEGMENTS);
  for segment_index in 0..CIRCLE_SEGMENTS {
    let angle = (segment_index as f32 / CIRCLE_SEGMENTS as f32) * TAU;
    vertices.push(Vec2::new(
      center_x + radius_x * angle.cos(),
      center_y + radius_y * angle.sin(),
    ));
  }
  vertices
}

/// Tessellate as a stroked ribbon (thickness > 0) or a closed pie sector
fn tessellate_arc(spec: &ArcSpec) -> Vec<Vec2> {
  // Choose segment count proportional to sweep angle
  let sweep = spec.end_angle - spec.start_angle;
  let segments = ((sweep.abs() / TAU) * MAX_ARC_SEGMENTS as f32)
    .ceil()
    .clamp(MIN_ARC_SEGMENTS as f32, MAX_ARC_SEGMENTS as f32) as usize;

  if spec.thickness > 0.0 {
    // Ribbon: trace outer edge forward then inner edge backward
    let half = spec.thickness * 0.5;
    let outer_radius_x = spec.radius_x + half;
    let outer_radius_y = spec.radius_y + half;
    let inner_radius_x = (spec.radius_x - half).max(0.0);
    let inner_radius_y = (spec.radius_y - half).max(0.0);

    let mut vertices = Vec::with_capacity((segments + 1) * 2);
    for step in 0..=segments {
      let ratio = step as f32 / segments as f32;
      let angle = spec.start_angle + sweep * ratio;
      vertices.push(Vec2::new(
        spec.center_x + outer_radius_x * angle.cos(),
        spec.center_y + outer_radius_y * angle.sin(),
      ));
    }
    for step in (0..=segments).rev() {
      let ratio = step as f32 / segments as f32;
      let angle = spec.start_angle + sweep * ratio;
      vertices.push(Vec2::new(
        spec.center_x + inner_radius_x * angle.cos(),
        spec.center_y + inner_radius_y * angle.sin(),
      ));
    }
    vertices
  } else {
    // Pie sector: fan from center through arc points
    let mut vertices = Vec::with_capacity(segments + 2);
    vertices.push(Vec2::new(spec.center_x, spec.center_y));
    for step in 0..=segments {
      let ratio = step as f32 / segments as f32;
      let angle = spec.start_angle + sweep * ratio;
      vertices.push(Vec2::new(
        spec.center_x + spec.radius_x * angle.cos(),
        spec.center_y + spec.radius_y * angle.sin(),
      ));
    }
    vertices
  }
}

/// Expand each segment into a quad to avoid self-intersection at concave bends
fn tessellate_polyline_segments(points: &[Vec2], half_width: f32) -> Vec<Vec<Vec2>> {
  let mut quads = Vec::with_capacity(points.len().saturating_sub(1));

  for pair in points.windows(2) {
    let start = pair[0];
    let end = pair[1];
    let delta = end - start;
    let length = delta.length();
    if length < 1e-6 {
      continue;
    }
    // Perpendicular offset scaled to half_width
    let perp = Vec2::new(-delta.y, delta.x) * (half_width / length);
    quads.push(vec![start + perp, end + perp, end - perp, start - perp]);
  }

  quads
}

#[cfg(test)]
mod tests {
  use std::f32::consts::{FRAC_PI_2, PI};

  use super::*;

  #[test]
  fn tessellates_circle_into_closed_polygon() {
    let shape = Shape2D::Circle {
      center_x: 0.5,
      center_y: 0.5,
      radius: 0.2,
    };
    let polys = tessellate_shape(&shape);
    assert_eq!(polys.len(), 1);
    assert_eq!(polys[0].len(), CIRCLE_SEGMENTS);
    for vertex in &polys[0] {
      let dist = (*vertex - Vec2::new(0.5, 0.5)).length();
      assert!((dist - 0.2).abs() < 1e-5);
    }
  }

  #[test]
  fn tessellates_stroked_arc_and_sector_arc() {
    let sector = Shape2D::Arc {
      center_x: 0.5,
      center_y: 0.5,
      radius_x: 0.3,
      radius_y: 0.2,
      start_angle: 0.0,
      end_angle: FRAC_PI_2,
      thickness: 0.0,
    };
    let sector_polygons = tessellate_shape(&sector);
    assert_eq!(sector_polygons.len(), 1);
    assert!(sector_polygons[0].len() >= MIN_ARC_SEGMENTS + 2);

    let ribbon = Shape2D::Arc {
      center_x: 0.5,
      center_y: 0.5,
      radius_x: 0.3,
      radius_y: 0.3,
      start_angle: 0.0,
      end_angle: PI,
      thickness: 0.05,
    };
    let ribbon_polys = tessellate_shape(&ribbon);
    assert_eq!(ribbon_polys.len(), 1);
    assert!(ribbon_polys[0].len() >= (MIN_ARC_SEGMENTS + 1) * 2);
  }
}

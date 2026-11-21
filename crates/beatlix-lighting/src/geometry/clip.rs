use glam::Vec2;

/// Sutherland-Hodgman; handles either winding order
pub fn clip_polygon_to_bounds(subject: &[Vec2], clip_bounds: &[Vec2]) -> Vec<Vec2> {
  if subject.len() < 3 || clip_bounds.len() < 3 {
    return Vec::new();
  }

  // Detect winding order and normalize to clockwise
  let area = compute_signed_area(clip_bounds);
  if area.abs() < 1e-10 {
    return Vec::new();
  }
  let oriented_clip: Vec<Vec2> = if area < 0.0 {
    clip_bounds.iter().rev().copied().collect()
  } else {
    clip_bounds.to_vec()
  };

  // Iteratively clip against each edge of the clip polygon
  let mut output = subject.to_vec();
  let mut scratch = Vec::with_capacity(subject.len() + clip_bounds.len());

  for edge_index in 0..oriented_clip.len() {
    if output.is_empty() {
      return Vec::new();
    }

    let edge_start = oriented_clip[edge_index];
    let edge_end = oriented_clip[(edge_index + 1) % oriented_clip.len()];
    let edge = edge_end - edge_start;
    scratch.clear();

    // Walk each vertex pair, emitting vertices and edge crossings
    let mut previous = *output.last().unwrap();
    let mut previous_inside = is_inside(edge, previous - edge_start);

    for &current in &output {
      let current_inside = is_inside(edge, current - edge_start);

      if current_inside {
        // Entering: emit crossing then current vertex
        if !previous_inside
          && let Some(crossing) = compute_line_intersection(previous, current, edge_start, edge_end)
        {
          scratch.push(crossing);
        }
        scratch.push(current);
      } else if previous_inside {
        // Leaving: emit crossing only
        if let Some(crossing) = compute_line_intersection(previous, current, edge_start, edge_end) {
          scratch.push(crossing);
        }
      }

      previous = current;
      previous_inside = current_inside;
    }

    // Swap buffers to avoid allocating a new vec each iteration
    std::mem::swap(&mut output, &mut scratch);
  }

  output
}

#[inline]
fn compute_signed_area(polygon: &[Vec2]) -> f32 {
  if polygon.len() < 3 {
    return 0.0;
  }

  // Shoelace formula: sum cross products of consecutive edge pairs
  let last = polygon.len() - 1;
  let mut sum = polygon[last].perp_dot(polygon[0]);
  for pair in polygon.windows(2) {
    sum += pair[0].perp_dot(pair[1]);
  }
  sum * 0.5
}

#[inline]
fn is_inside(edge: Vec2, to_point: Vec2) -> bool {
  edge.perp_dot(to_point) >= 0.0
}

#[inline]
fn compute_line_intersection(
  line_a_start: Vec2,
  line_a_end: Vec2,
  line_b_start: Vec2,
  line_b_end: Vec2,
) -> Option<Vec2> {
  let direction_a = line_a_end - line_a_start;
  let direction_b = line_b_end - line_b_start;
  let denominator = direction_a.perp_dot(direction_b);

  if denominator.abs() < 1e-10 {
    return None;
  }

  // Parametric intersection: t = cross(offset, direction_b) / cross(direction_a, direction_b)
  let offset = line_b_start - line_a_start;
  let parameter = offset.perp_dot(direction_b) / denominator;
  Some(line_a_start + direction_a * parameter)
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn clips_against_ccw_and_cw_bounds_identically() {
    let subject = vec![
      Vec2::new(0.2, 0.2),
      Vec2::new(0.8, 0.2),
      Vec2::new(0.8, 0.8),
      Vec2::new(0.2, 0.8),
    ];

    let cw_clip = vec![
      Vec2::new(0.0, 0.0),
      Vec2::new(0.5, 0.0),
      Vec2::new(0.5, 0.5),
      Vec2::new(0.0, 0.5),
    ];
    let ccw_clip: Vec<Vec2> = cw_clip.iter().rev().copied().collect();

    let clipped_cw = clip_polygon_to_bounds(&subject, &cw_clip);
    let clipped_ccw = clip_polygon_to_bounds(&subject, &ccw_clip);

    assert_eq!(clipped_cw.len(), 4);
    assert_eq!(clipped_ccw.len(), 4);
    assert!((compute_signed_area(&clipped_cw).abs() - 0.09).abs() < 1e-5);
    assert!((compute_signed_area(&clipped_ccw).abs() - 0.09).abs() < 1e-5);
  }
}

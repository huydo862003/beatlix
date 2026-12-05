use super::Rect2D;

/// Subtract axis-aligned rectangular holes from an outer rect into non-overlapping strips
pub fn subtract_holes(outer: Rect2D, holes: &[Rect2D]) -> Vec<Rect2D> {
  // Start with the full outer rect, then iteratively split by each hole
  let mut rects = vec![outer];

  for hole in holes {
    if hole.width <= 0.0 || hole.height <= 0.0 {
      continue;
    }

    // Each existing rect may split into up to 4 strips around this hole
    let mut next = Vec::with_capacity(rects.len() * 4);
    for rect in rects {
      subtract_rect(rect, *hole, &mut next);
    }
    rects = next;
  }

  rects
}

/// Split a rect into up to 4 strips around a hole's overlap
fn subtract_rect(rect: Rect2D, hole: Rect2D, output: &mut Vec<Rect2D>) {
  // Compute absolute edges for both rects
  let rect_left = rect.left;
  let rect_top = rect.top;
  let rect_right = rect.left + rect.width;
  let rect_bottom = rect.top + rect.height;

  // Clamp hole to the rect's bounds
  let hole_left = hole.left.max(rect_left);
  let hole_top = hole.top.max(rect_top);
  let hole_right = (hole.left + hole.width).min(rect_right);
  let hole_bottom = (hole.top + hole.height).min(rect_bottom);

  // No overlap: keep the original rect unchanged
  if hole_left >= hole_right || hole_top >= hole_bottom {
    output.push(rect);
    return;
  }

  // Emit the 4 surrounding strips (top, bottom, left, right) if they have area
  const EPSILON: f32 = 1e-5;

  if hole_top - rect_top > EPSILON {
    output.push(Rect2D {
      left: rect_left,
      top: rect_top,
      width: rect_right - rect_left,
      height: hole_top - rect_top,
    });
  }

  if rect_bottom - hole_bottom > EPSILON {
    output.push(Rect2D {
      left: rect_left,
      top: hole_bottom,
      width: rect_right - rect_left,
      height: rect_bottom - hole_bottom,
    });
  }

  if hole_left - rect_left > EPSILON {
    output.push(Rect2D {
      left: rect_left,
      top: hole_top,
      width: hole_left - rect_left,
      height: hole_bottom - hole_top,
    });
  }

  if rect_right - hole_right > EPSILON {
    output.push(Rect2D {
      left: hole_right,
      top: hole_top,
      width: rect_right - hole_right,
      height: hole_bottom - hole_top,
    });
  }
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn carves_centered_hole_into_four_strips() {
    let outer = Rect2D {
      left: 0.0,
      top: 0.0,
      width: 1.0,
      height: 0.6,
    };
    let hole = Rect2D {
      left: 0.2,
      top: 0.1,
      width: 0.6,
      height: 0.3,
    };
    let strips = subtract_holes(outer, &[hole]);
    assert_eq!(strips.len(), 4);
  }
}

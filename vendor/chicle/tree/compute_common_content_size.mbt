// Copyright 2025 International Digital Economy Academy
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

///|
fn compute_content_size_contribution(
  location : Point[Double],
  size : Size[Double],
  content_size : Size[Double],
  overflow : Point[Overflow],
) -> Size[Double] {
  let contribution_size = Size(
    width=match overflow.x {
      OverflowVisible => @util.max_double(size.width, content_size.width)
      _ => size.width
    },
    height=match overflow.y {
      OverflowVisible => @util.max_double(size.height, content_size.height)
      _ => size.height
    },
  )
  if contribution_size.width > 0.0 && contribution_size.height > 0.0 {
    Size(
      width=location.x + contribution_size.width,
      height=location.y + contribution_size.height,
    )
  } else {
    Size::zero()
  }
}

///|
fn is_column(direction : FlexDirection) -> Bool {
  match direction {
    FlexRow => false
    FlexRowReverse => false
    FlexColumn => true
    FlexColumnReverse => true
  }
}

///|
fn main {
  let app = @ui.App::new()
  @showcase.bind_counter_keys(app)
  @android.run(app, background=@scene.rgb(0xF8FAFCU), (window, app) => {
    window.set_root(app.new_entity(@showcase.Counter::new))
  })
}

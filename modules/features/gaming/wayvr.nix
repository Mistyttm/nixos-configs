{...}: {
  flake.homeModules.wayvr = {pkgs, ...}: {
    # Files load alphabetically, so this must sort after WayVR's own zz-saved-config.json5.
    xdg.configFile."wayvr/conf.d/zzz-nix.yaml".source = (pkgs.formats.yaml {}).generate "wayvr.yaml" {
      # General
      language = "English";
      tutorial_graduated = true;
      autostart_apps = [
        {
          name = "VRCVideoCacher";
          argv = ["VRCVideoCacher" "--no-gui"];
          env = [];
          resolution = [1280 720];
          pos_mode = "Float";
          userdata = {};
        }
      ];
      # app_id is the .desktop file name; Steam creates the ones for games.
      pinned_apps = [
        {
          app_id = "VRChat";
          compositor_mode = "Cage";
          pos_mode = "Floating";
          orientation_mode = "Wide";
          res_mode = "Res1080";
        }
        {
          app_id = "Beat Saber";
          compositor_mode = "Cage";
          pos_mode = "Floating";
          orientation_mode = "Wide";
          res_mode = "Res1080";
        }
        {
          app_id = "vrcx";
          compositor_mode = "Native";
          pos_mode = "Floating";
          orientation_mode = "Wide";
          res_mode = "Res1080";
        }
      ];
      custom_panels = [];
      xwayland_by_default = false;
      osc_out_port = 9000;

      # Appearance
      color_palette = "Rosé Pine";
      theme_path = "theme";
      ui_animation_speed = 1.0;
      ui_round_multiplier = 1.0;
      ui_gradient_intensity = 0.3;
      opaque_background = false;
      show_username = true;
      show_grab_help = true;

      # Watch
      enable_watch = true;
      sets_on_watch = true;
      watch_view_angle_min = 0.5;
      watch_view_angle_max = 0.7;
      clock_12h = false;
      timezones = ["Australia/Melbourne" "America/New_York"];

      # Notifications: Center, Watch or Hide
      notifications_enabled = true;
      notifications_sound_enabled = true;
      notification_topics = {
        System = "Center";
        DesktopNotification = "Center";
        XSNotification = "Center";
        IpdChange = "Hide";
      };

      # Keyboard
      keyboard_model = "Ansi";
      keyboard_layouts = ["us"];
      keyboard_scale = 1.0;
      keyboard_sound_enabled = true;
      keyboard_middle_click_mode = "None";

      # Overlays
      default_overlay_scale = 1.0;
      default_opacity = 1.0;
      default_curvature = 0.15;
      default_positioning = "Floating";
      snap_angle_deg = 0.0;
      allow_sliding = true;
      middle_grabs_single = false;

      # Pointer and input
      pointer_lerp_factor = 0.3;
      click_freeze_time_ms = 300;
      long_press_duration = 1.0;
      mouse_move_interval_ms = 10;
      scroll_speed = 1.0;
      invert_scroll_direction_x = false;
      invert_scroll_direction_y = false;
      left_handed_mouse = false;
      focus_follows_mouse_mode = false;
      context_menu_hold_and_release = false;
      input_emulation_method = "Uinput";
      wvr_input_capture = "None";
      wvr_mouse_acceleration = true;
      wvr_mouse_speed = 0.0;
      handsfree_pointer = "Hmd";
      handsfree_alt_tab = "Hmd";
      alt_click_down = [];
      alt_click_up = [];

      # Games
      block_game_input = true;
      block_game_input_ignore_watch = true;
      block_poses_on_kbd_interaction = true;

      # Screen capture
      capture_method = "Auto";
      screen_render_down = false;
      screen_max_height = 1440;
      upright_screen_fix = false;
      double_cursor_fix = false;

      # Background
      use_passthrough = true;
      use_skybox = true;
      skybox_texture = "";
      grid_opacity = 1.0;
      chroma_key_params = {
        hsv_min = [0.333333 1.0 1.0];
        hsv_max = [0.333333 1.0 1.0];
        curve = 0.0;
        despill = 0.0;
      };

      # Playspace
      space_drag_multiplier = 1.0;
      space_drag_unlocked = true;
      space_drag_affects_world = false;
      space_rotate_unlocked = false;
      space_gravity_enabled = false;
      space_gravity_gravity = 1.0;
      space_gravity_damping = 1.0;
      space_gravity_fling_strength = 1.0;
      space_gravity_ground_friction = 1.0;
      space_gravity_floor_height = 0.0;

      # Speech to text
      stt_provider = "WhisperStt";
      whisper_model = "";
      whisper_gpu = 0;
      whisper_recent_languages = [];
    };

    # Replaces the whole Touch profile. VRChat uses Y for its menu but leaves the menu button free.
    xdg.configFile."wayvr/openxr_actions.json5".text = builtins.toJSON [
      {
        profile = "/interaction_profiles/oculus/touch_controller";
        pose = {
          left = "/user/hand/left/input/aim/pose";
          right = "/user/hand/right/input/aim/pose";
        };
        haptic = {
          left = "/user/hand/left/output/haptic";
          right = "/user/hand/right/output/haptic";
        };
        click = {
          left = "/user/hand/left/input/trigger/value";
          right = "/user/hand/right/input/trigger/value";
        };
        grab = {
          left = "/user/hand/left/input/squeeze/value";
          right = "/user/hand/right/input/squeeze/value";
        };
        scroll = {
          left = "/user/hand/left/input/thumbstick";
          right = "/user/hand/right/input/thumbstick";
        };
        show_hide = {
          double_click = true;
          left = "/user/hand/left/input/menu/click";
        };
        space_drag.left = "/user/hand/left/input/menu/click";
        space_reset = {
          triple_click = true;
          left = "/user/hand/left/input/menu/click";
        };
        click_modifier_right = {
          left = "/user/hand/left/input/y/touch";
          right = "/user/hand/right/input/b/touch";
        };
        click_modifier_middle = {
          left = "/user/hand/left/input/x/touch";
          right = "/user/hand/right/input/a/touch";
        };
        move_mouse = {
          left = "/user/hand/left/input/trigger/touch";
          right = "/user/hand/right/input/trigger/touch";
        };
      }
    ];
  };
}

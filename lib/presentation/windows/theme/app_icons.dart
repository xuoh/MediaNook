import 'package:fluent_ui/fluent_ui.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart' as fi;

/// Unified modern rounded icon tokens backed by Windows 11 Fluent System Icons,
/// replacing legacy Win10 Segoe MDL2 (`FluentIcons.*`) glyphs across the app.
abstract final class AppIcons {
  // Primary navigation (regular / filled pairs)
  static const IconData home = fi.FluentIcons.home_20_regular;
  static const IconData homeFilled = fi.FluentIcons.home_20_filled;
  static const IconData book = fi.FluentIcons.book_open_20_regular;
  static const IconData bookFilled = fi.FluentIcons.book_open_20_filled;
  static const IconData comic = fi.FluentIcons.image_multiple_20_regular;
  static const IconData comicFilled = fi.FluentIcons.image_multiple_20_filled;
  static const IconData video = fi.FluentIcons.movies_and_tv_20_regular;
  static const IconData videoFilled = fi.FluentIcons.movies_and_tv_20_filled;
  static const IconData history = fi.FluentIcons.history_20_regular;
  static const IconData historyFilled = fi.FluentIcons.history_20_filled;
  static const IconData sources = fi.FluentIcons.folder_20_regular;
  static const IconData sourcesFilled = fi.FluentIcons.folder_20_filled;
  static const IconData settings = fi.FluentIcons.settings_20_regular;
  static const IconData settingsFilled = fi.FluentIcons.settings_20_filled;
  static const IconData collection = fi.FluentIcons.collections_20_regular;
  static const IconData collectionFilled = fi.FluentIcons.collections_20_filled;
  static const IconData library = fi.FluentIcons.library_20_regular;

  // Shell & chrome
  static const IconData panelLeft = fi.FluentIcons.panel_left_20_regular;
  static const IconData search = fi.FluentIcons.search_20_regular;
  static const IconData back = fi.FluentIcons.arrow_left_20_regular;
  static const IconData forward = fi.FluentIcons.arrow_right_20_regular;
  static const IconData chevronRight = fi.FluentIcons.chevron_right_20_regular;
  static const IconData chevronDown = fi.FluentIcons.chevron_down_20_regular;
  static const IconData close = fi.FluentIcons.dismiss_20_regular;
  static const IconData add = fi.FluentIcons.add_20_regular;
  static const IconData more = fi.FluentIcons.more_horizontal_20_regular;

  // Actions & library controls
  static const IconData refresh = fi.FluentIcons.arrow_sync_20_regular;
  static const IconData grid = fi.FluentIcons.grid_20_regular;
  static const IconData gridFilled = fi.FluentIcons.grid_20_filled;
  static const IconData list = fi.FluentIcons.text_bullet_list_ltr_20_regular;
  static const IconData sort = fi.FluentIcons.arrow_sort_20_regular;
  static const IconData filter = fi.FluentIcons.filter_20_regular;
  static const IconData play = fi.FluentIcons.play_20_filled;
  static const IconData playRegular = fi.FluentIcons.play_20_regular;
  static const IconData pause = fi.FluentIcons.pause_20_filled;
  static const IconData check = fi.FluentIcons.checkmark_20_regular;
  static const IconData checkCircle = fi.FluentIcons.checkmark_circle_20_filled;
  static const IconData checkboxMultiple =
      fi.FluentIcons.multiselect_ltr_20_regular;
  static const IconData edit = fi.FluentIcons.edit_20_regular;
  static const IconData delete = fi.FluentIcons.delete_20_regular;
  static const IconData folderOpen = fi.FluentIcons.folder_open_20_regular;
  static const IconData folderAdd = fi.FluentIcons.folder_add_20_regular;
  static const IconData image = fi.FluentIcons.image_20_regular;
  static const IconData info = fi.FluentIcons.info_20_regular;
  static const IconData sparkles = fi.FluentIcons.sparkle_20_regular;
  static const IconData cloudSync = fi.FluentIcons.cloud_arrow_down_20_regular;
  static const IconData darkTheme = fi.FluentIcons.weather_moon_20_regular;
  static const IconData lightTheme = fi.FluentIcons.weather_sunny_20_regular;
  static const IconData palette = fi.FluentIcons.color_20_regular;
  static const IconData globe = fi.FluentIcons.globe_20_regular;
  static const IconData globeFilled = fi.FluentIcons.globe_20_filled;
  static const IconData code = fi.FluentIcons.code_20_regular;
  static const IconData download = fi.FluentIcons.arrow_download_20_regular;
  static const IconData upload = fi.FluentIcons.arrow_upload_20_regular;
  static const IconData link = fi.FluentIcons.link_20_regular;
  static const IconData hardDrive = fi.FluentIcons.hard_drive_20_regular;
  static const IconData archive = fi.FluentIcons.archive_20_regular;
  static const IconData broom = fi.FluentIcons.broom_20_regular;
  static const IconData bookmark = fi.FluentIcons.bookmark_20_regular;
  static const IconData bookmarkFilled = fi.FluentIcons.bookmark_20_filled;
  static const IconData star = fi.FluentIcons.star_20_filled;
  static const IconData warning = fi.FluentIcons.warning_20_regular;
  static const IconData document = fi.FluentIcons.document_20_regular;
  static const IconData openExternal = fi.FluentIcons.open_20_regular;
  static const IconData zoomIn = fi.FluentIcons.zoom_in_20_regular;
  static const IconData zoomOut = fi.FluentIcons.zoom_out_20_regular;
  static const IconData fullScreen = fi.FluentIcons.full_screen_maximize_20_regular;
  static const IconData fullScreenExit =
      fi.FluentIcons.full_screen_minimize_20_regular;
  static const IconData eye = fi.FluentIcons.eye_20_regular;
  static const IconData clock = fi.FluentIcons.clock_20_regular;
  static const IconData keyboard = fi.FluentIcons.keyboard_20_regular;
  static const IconData tag = fi.FluentIcons.tag_20_regular;

  // Reader, PDF, Comic & Video detail controls
  static const IconData chevronLeft = fi.FluentIcons.chevron_left_20_regular;
  static const IconData pin = fi.FluentIcons.pin_20_regular;
  static const IconData pinFilled = fi.FluentIcons.pin_20_filled;
  static const IconData target = fi.FluentIcons.my_location_20_regular;
  static const IconData panelRight = fi.FluentIcons.panel_right_20_regular;
  static const IconData singleColumn = fi.FluentIcons.text_column_one_20_regular;
  static const IconData twoColumn = fi.FluentIcons.text_column_two_20_regular;
  static const IconData layoutTwoCol =
      fi.FluentIcons.layout_column_two_20_regular;
  static const IconData continuousScroll =
      fi.FluentIcons.reading_mode_mobile_20_regular;
  static const IconData pageFit = fi.FluentIcons.page_fit_20_regular;
  static const IconData fitWidth = fi.FluentIcons.arrow_autofit_width_20_regular;
  static const IconData fitHeight =
      fi.FluentIcons.arrow_autofit_height_20_regular;
  static const IconData fitContent =
      fi.FluentIcons.arrow_autofit_content_20_regular;
  static const IconData scaleFit = fi.FluentIcons.scale_fit_20_regular;
  static const IconData lineSpacing =
      fi.FluentIcons.text_line_spacing_20_regular;
  static const IconData alignCenter =
      fi.FluentIcons.text_align_center_20_regular;
  static const IconData alignJustify =
      fi.FluentIcons.text_align_justify_20_regular;
  static const IconData bidirectionalWidth =
      fi.FluentIcons.arrow_bidirectional_left_right_20_regular;
  static const IconData pdf = fi.FluentIcons.document_pdf_20_regular;
  static const IconData singlePage = fi.FluentIcons.document_one_page_20_regular;
  static const IconData stats = fi.FluentIcons.data_bar_vertical_20_regular;
  static const IconData speed = fi.FluentIcons.top_speed_20_regular;
  static const IconData subtract = fi.FluentIcons.subtract_20_regular;
  static const IconData swap = fi.FluentIcons.arrow_swap_20_regular;
  static const IconData translate = fi.FluentIcons.translate_20_regular;
  static const IconData starOutline = fi.FluentIcons.star_20_regular;
  static const IconData copy = fi.FluentIcons.copy_20_regular;
  static const IconData highlight = fi.FluentIcons.highlight_20_regular;
  static const IconData person = fi.FluentIcons.person_20_regular;
  static const IconData prohibited = fi.FluentIcons.prohibited_20_regular;
  static const IconData shield = fi.FluentIcons.shield_20_regular;

  // Built-in video & audio player controls
  static const IconData subtitles = fi.FluentIcons.closed_caption_20_regular;
  static const IconData danmakuOff = fi.FluentIcons.comment_off_20_regular;
  static const IconData danmaku = fi.FluentIcons.comment_20_regular;
  static const IconData chat = fi.FluentIcons.chat_20_regular;
  static const IconData volume = fi.FluentIcons.speaker_2_20_regular;
  static const IconData volumeMute = fi.FluentIcons.speaker_mute_20_regular;
  static const IconData skipNext = fi.FluentIcons.next_20_regular;
  static const IconData skipPrev = fi.FluentIcons.previous_20_regular;
  static const IconData fastForward = fi.FluentIcons.fast_forward_20_regular;
  static const IconData rewind = fi.FluentIcons.rewind_20_regular;
  static const IconData audio = fi.FluentIcons.music_note_2_20_regular;
  static const IconData audioFilled = fi.FluentIcons.music_note_2_20_filled;
  static const IconData headphones = fi.FluentIcons.headphones_20_regular;
  static const IconData shuffle = fi.FluentIcons.arrow_shuffle_20_regular;
  static const IconData repeatAll = fi.FluentIcons.arrow_repeat_all_20_regular;
  static const IconData repeatOne =
      fi.FluentIcons.arrow_repeat_1_20_regular;
  static const IconData repeatOff =
      fi.FluentIcons.arrow_repeat_all_off_20_regular;
  static const IconData sleepTimer = fi.FluentIcons.timer_20_regular;
  static const IconData lyrics = fi.FluentIcons.text_quote_20_regular;
  static const IconData queue = fi.FluentIcons.apps_list_20_regular;
  static const IconData expandUp = fi.FluentIcons.chevron_up_20_regular;
  static const IconData dragHandle =
      fi.FluentIcons.re_order_dots_vertical_20_regular;
  static const IconData flash = fi.FluentIcons.flash_20_regular;
  static const IconData arrowUp = fi.FluentIcons.arrow_up_20_regular;
  static const IconData arrowDown = fi.FluentIcons.arrow_down_20_regular;
  static const IconData camera = fi.FluentIcons.camera_20_regular;
  static const IconData share = fi.FluentIcons.share_20_regular;
  static const IconData desktop = fi.FluentIcons.desktop_20_regular;
  static const IconData mic = fi.FluentIcons.mic_20_regular;
  static const IconData micOff = fi.FluentIcons.mic_off_20_regular;
  static const IconData send = fi.FluentIcons.send_20_regular;
  static const IconData windowMultiple =
      fi.FluentIcons.window_multiple_20_regular;
  static const IconData bot = fi.FluentIcons.bot_20_regular;
  static const IconData botFilled = fi.FluentIcons.bot_20_filled;
}

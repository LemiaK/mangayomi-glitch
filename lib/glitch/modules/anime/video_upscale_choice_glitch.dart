import 'package:mangayomi/glitch/providers/video_enhance_glitch.dart';

/// Short guidance shown beneath video mode names in selection sheets; null for
/// any other kind of choice.
String? videoChoiceSubtitleGlitch(
  UpscaleChoiceGlitch mode,
  bool ko, [
  VideoPlatformGlitch? platform,
]) => switch (mode) {
  final VideoUpscaleModeGlitch upscale => videoUpscaleModeSubtitleGlitch(
    upscale,
    ko,
    platform,
  ),
  final VideoInterpolationModeGlitch interpolation =>
    videoInterpolationModeSubtitleGlitch(interpolation, ko),
  _ => null,
};

/// On Android, FSR 1 and ArtCNN copy decoded frames, which costs battery.
String videoUpscaleModeSubtitleGlitch(
  VideoUpscaleModeGlitch mode,
  bool ko, [
  VideoPlatformGlitch? platform,
]) {
  final android =
      (platform ?? VideoPlatformGlitch.current) == VideoPlatformGlitch.android;
  final battery = android && mode.planar
      ? (ko ? ' · 배터리를 더 씀' : ' · uses more battery')
      : '';
  return switch (mode) {
    VideoUpscaleModeGlitch.off => ko ? '원본 영상으로 보기' : 'Play the original video',
    VideoUpscaleModeGlitch.videoToolbox =>
      ko ? 'Apple 기기의 기본 초해상도' : 'Built-in super resolution on Apple devices',
    VideoUpscaleModeGlitch.metalFx =>
      ko ? 'Apple 기기의 기본 화면 확대' : 'Built-in image scaling on Apple devices',
    VideoUpscaleModeGlitch.anime4k =>
      ko ? '애니 외곽선을 또렷하게 · 기본 추천' : 'Sharper anime outlines · a good default',
    VideoUpscaleModeGlitch.fsr =>
      '${ko ? '가벼운 확대 · 저사양 기기나 실사 영상' : 'Light upscaling for weaker devices or live action'}$battery',
    VideoUpscaleModeGlitch.artcnn =>
      '${ko ? '애니 선화를 신경망으로 2배 확대 · 무거움' : 'Neural 2x upscaling for anime line art · heavier'}$battery',
  };
}

String videoInterpolationModeSubtitleGlitch(
  VideoInterpolationModeGlitch mode,
  bool ko,
) => switch (mode) {
  VideoInterpolationModeGlitch.off =>
    ko ? '원본 프레임으로 보기' : 'Play the original frames',
  VideoInterpolationModeGlitch.vtFrameInterpolation =>
    ko
        ? 'Apple 기기의 기본 프레임 보간'
        : 'Built-in frame interpolation on Apple devices',
  VideoInterpolationModeGlitch.framerate =>
    ko ? '중간 프레임을 만들어 더 부드럽게' : 'Adds in-between frames for smoother motion',
};

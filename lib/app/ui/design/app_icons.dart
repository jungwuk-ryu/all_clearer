// tool/build_fonts.py가 만든 파일입니다. 직접 고치지 마세요.
import 'package:flutter/widgets.dart';

/// Phosphor Icons(MIT)에서 앱이 쓰는 것만 골라낸 아이콘.
abstract final class AppIcons {
  static const ticket =
      IconData(0xe490, fontFamily: 'AllClearIcons');
  static const tap =
      IconData(0xec90, fontFamily: 'AllClearIcons');
  static const book =
      IconData(0xe0e6, fontFamily: 'AllClearIcons');
  static const gear =
      IconData(0xe272, fontFamily: 'AllClearIcons');
  static const plus =
      IconData(0xe3d4, fontFamily: 'AllClearIcons');
  static const minus =
      IconData(0xe32a, fontFamily: 'AllClearIcons');
  static const bell =
      IconData(0xe0ce, fontFamily: 'AllClearIcons');
  static const bellOff =
      IconData(0xe0d4, fontFamily: 'AllClearIcons');
  static const sound =
      IconData(0xe44a, fontFamily: 'AllClearIcons');
  static const soundOff =
      IconData(0xe45a, fontFamily: 'AllClearIcons');
  static const vibrate =
      IconData(0xe4d8, fontFamily: 'AllClearIcons');
  static const voice =
      IconData(0xeca8, fontFamily: 'AllClearIcons');
  static const flash =
      IconData(0xe2de, fontFamily: 'AllClearIcons');
  static const pip =
      IconData(0xe64c, fontFamily: 'AllClearIcons');
  static const split =
      IconData(0xe870, fontFamily: 'AllClearIcons');
  static const external =
      IconData(0xe5de, fontFamily: 'AllClearIcons');
  static const clock =
      IconData(0xe19a, fontFamily: 'AllClearIcons');
  static const timer =
      IconData(0xe492, fontFamily: 'AllClearIcons');
  static const hourglass =
      IconData(0xe2b8, fontFamily: 'AllClearIcons');
  static const check =
      IconData(0xe182, fontFamily: 'AllClearIcons');
  static const checkCircle =
      IconData(0xe184, fontFamily: 'AllClearIcons');
  static const warning =
      IconData(0xe4e0, fontFamily: 'AllClearIcons');
  static const warningCircle =
      IconData(0xe4e2, fontFamily: 'AllClearIcons');
  static const info =
      IconData(0xe2ce, fontFamily: 'AllClearIcons');
  static const question =
      IconData(0xe3e8, fontFamily: 'AllClearIcons');
  static const wifi =
      IconData(0xe4ea, fontFamily: 'AllClearIcons');
  static const cellular =
      IconData(0xe142, fontFamily: 'AllClearIcons');
  static const pulse =
      IconData(0xe000, fontFamily: 'AllClearIcons');
  static const clipboard =
      IconData(0xe198, fontFamily: 'AllClearIcons');
  static const calendar =
      IconData(0xe10a, fontFamily: 'AllClearIcons');
  static const calendarCheck =
      IconData(0xe712, fontFamily: 'AllClearIcons');
  static const caretRight =
      IconData(0xe13a, fontFamily: 'AllClearIcons');
  static const caretLeft =
      IconData(0xe138, fontFamily: 'AllClearIcons');
  static const caretDown =
      IconData(0xe136, fontFamily: 'AllClearIcons');
  static const caretUp =
      IconData(0xe13c, fontFamily: 'AllClearIcons');
  static const arrowRight =
      IconData(0xe06c, fontFamily: 'AllClearIcons');
  static const arrowLeft =
      IconData(0xe058, fontFamily: 'AllClearIcons');
  static const close =
      IconData(0xe4f6, fontFamily: 'AllClearIcons');
  static const trash =
      IconData(0xe4a6, fontFamily: 'AllClearIcons');
  static const pencil =
      IconData(0xe3b4, fontFamily: 'AllClearIcons');
  static const share =
      IconData(0xeaf0, fontFamily: 'AllClearIcons');
  static const copy =
      IconData(0xe1ca, fontFamily: 'AllClearIcons');
  static const play =
      IconData(0xe3d0, fontFamily: 'AllClearIcons');
  static const pause =
      IconData(0xe39e, fontFamily: 'AllClearIcons');
  static const target =
      IconData(0xe47c, fontFamily: 'AllClearIcons');
  static const crosshair =
      IconData(0xe1d6, fontFamily: 'AllClearIcons');
  static const metronome =
      IconData(0xec8e, fontFamily: 'AllClearIcons');
  static const seat =
      IconData(0xeb8e, fontFamily: 'AllClearIcons');
  static const puzzle =
      IconData(0xe596, fontFamily: 'AllClearIcons');
  static const queue =
      IconData(0xe68e, fontFamily: 'AllClearIcons');
  static const card =
      IconData(0xe1d2, fontFamily: 'AllClearIcons');
  static const path =
      IconData(0xe39c, fontFamily: 'AllClearIcons');
  static const sparkle =
      IconData(0xe6a2, fontFamily: 'AllClearIcons');
  static const globe =
      IconData(0xe288, fontFamily: 'AllClearIcons');
  static const link =
      IconData(0xe2e2, fontFamily: 'AllClearIcons');
  static const search =
      IconData(0xe30c, fontFamily: 'AllClearIcons');
  static const eye =
      IconData(0xe220, fontFamily: 'AllClearIcons');
  static const moon =
      IconData(0xe330, fontFamily: 'AllClearIcons');
  static const sun =
      IconData(0xe472, fontFamily: 'AllClearIcons');
  static const device =
      IconData(0xe1e0, fontFamily: 'AllClearIcons');
  static const refresh =
      IconData(0xe094, fontFamily: 'AllClearIcons');
  static const undo =
      IconData(0xe038, fontFamily: 'AllClearIcons');
  static const repeat =
      IconData(0xe3f6, fontFamily: 'AllClearIcons');
  static const sealCheck =
      IconData(0xe606, fontFamily: 'AllClearIcons');
  static const trophy =
      IconData(0xe67e, fontFamily: 'AllClearIcons');
  static const chart =
      IconData(0xe156, fontFamily: 'AllClearIcons');
  static const sliders =
      IconData(0xe434, fontFamily: 'AllClearIcons');
  static const list =
      IconData(0xeadc, fontFamily: 'AllClearIcons');
  static const more =
      IconData(0xe1fe, fontFamily: 'AllClearIcons');
  static const music =
      IconData(0xe340, fontFamily: 'AllClearIcons');
  static const baseball =
      IconData(0xe71a, fontFamily: 'AllClearIcons');
  static const school =
      IconData(0xe62c, fontFamily: 'AllClearIcons');
  static const bag =
      IconData(0xe416, fontFamily: 'AllClearIcons');
  static const film =
      IconData(0xe8c2, fontFamily: 'AllClearIcons');
  static const train =
      IconData(0xe496, fontFamily: 'AllClearIcons');
  static const heart =
      IconData(0xe2a8, fontFamily: 'AllClearIcons');
  static const star =
      IconData(0xe46a, fontFamily: 'AllClearIcons');
  static const bluetooth =
      IconData(0xe0da, fontFamily: 'AllClearIcons');
  static const fingerprint =
      IconData(0xe23e, fontFamily: 'AllClearIcons');
  static const shield =
      IconData(0xe40c, fontFamily: 'AllClearIcons');
  static const palette =
      IconData(0xe6c8, fontFamily: 'AllClearIcons');
  static const note =
      IconData(0xe34c, fontFamily: 'AllClearIcons');
  static const code =
      IconData(0xe1bc, fontFamily: 'AllClearIcons');
  static const headphones =
      IconData(0xe2a6, fontFamily: 'AllClearIcons');
  static const download =
      IconData(0xe20c, fontFamily: 'AllClearIcons');
  static const sunrise =
      IconData(0xe5b6, fontFamily: 'AllClearIcons');
  static const eyeOff =
      IconData(0xe224, fontFamily: 'AllClearIcons');
  static const circle =
      IconData(0xe18a, fontFamily: 'AllClearIcons');
  static const expand =
      IconData(0xe0a6, fontFamily: 'AllClearIcons');
  static const confetti =
      IconData(0xe81a, fontFamily: 'AllClearIcons');
  static const squares =
      IconData(0xe464, fontFamily: 'AllClearIcons');
  static const scissors =
      IconData(0xeae0, fontFamily: 'AllClearIcons');
  static const lock =
      IconData(0xe308, fontFamily: 'AllClearIcons');
  static const countdown =
      IconData(0xed2c, fontFamily: 'AllClearIcons');
  static const send =
      IconData(0xe398, fontFamily: 'AllClearIcons');
  static const stack =
      IconData(0xe466, fontFamily: 'AllClearIcons');
  static const ticketFill =
      IconData(0xe490, fontFamily: 'AllClearIconsFill');
  static const tapFill =
      IconData(0xec90, fontFamily: 'AllClearIconsFill');
  static const bookFill =
      IconData(0xe0e6, fontFamily: 'AllClearIconsFill');
  static const gearFill =
      IconData(0xe272, fontFamily: 'AllClearIconsFill');
  static const plusFill =
      IconData(0xe3d4, fontFamily: 'AllClearIconsFill');
  static const minusFill =
      IconData(0xe32a, fontFamily: 'AllClearIconsFill');
  static const bellFill =
      IconData(0xe0ce, fontFamily: 'AllClearIconsFill');
  static const bellOffFill =
      IconData(0xe0d4, fontFamily: 'AllClearIconsFill');
  static const soundFill =
      IconData(0xe44a, fontFamily: 'AllClearIconsFill');
  static const soundOffFill =
      IconData(0xe45a, fontFamily: 'AllClearIconsFill');
  static const vibrateFill =
      IconData(0xe4d8, fontFamily: 'AllClearIconsFill');
  static const voiceFill =
      IconData(0xeca8, fontFamily: 'AllClearIconsFill');
  static const flashFill =
      IconData(0xe2de, fontFamily: 'AllClearIconsFill');
  static const pipFill =
      IconData(0xe64c, fontFamily: 'AllClearIconsFill');
  static const splitFill =
      IconData(0xe870, fontFamily: 'AllClearIconsFill');
  static const externalFill =
      IconData(0xe5de, fontFamily: 'AllClearIconsFill');
  static const clockFill =
      IconData(0xe19a, fontFamily: 'AllClearIconsFill');
  static const timerFill =
      IconData(0xe492, fontFamily: 'AllClearIconsFill');
  static const hourglassFill =
      IconData(0xe2b8, fontFamily: 'AllClearIconsFill');
  static const checkFill =
      IconData(0xe182, fontFamily: 'AllClearIconsFill');
  static const checkCircleFill =
      IconData(0xe184, fontFamily: 'AllClearIconsFill');
  static const warningFill =
      IconData(0xe4e0, fontFamily: 'AllClearIconsFill');
  static const warningCircleFill =
      IconData(0xe4e2, fontFamily: 'AllClearIconsFill');
  static const infoFill =
      IconData(0xe2ce, fontFamily: 'AllClearIconsFill');
  static const questionFill =
      IconData(0xe3e8, fontFamily: 'AllClearIconsFill');
  static const wifiFill =
      IconData(0xe4ea, fontFamily: 'AllClearIconsFill');
  static const cellularFill =
      IconData(0xe142, fontFamily: 'AllClearIconsFill');
  static const pulseFill =
      IconData(0xe000, fontFamily: 'AllClearIconsFill');
  static const clipboardFill =
      IconData(0xe198, fontFamily: 'AllClearIconsFill');
  static const calendarFill =
      IconData(0xe10a, fontFamily: 'AllClearIconsFill');
  static const calendarCheckFill =
      IconData(0xe712, fontFamily: 'AllClearIconsFill');
  static const caretRightFill =
      IconData(0xe13a, fontFamily: 'AllClearIconsFill');
  static const caretLeftFill =
      IconData(0xe138, fontFamily: 'AllClearIconsFill');
  static const caretDownFill =
      IconData(0xe136, fontFamily: 'AllClearIconsFill');
  static const caretUpFill =
      IconData(0xe13c, fontFamily: 'AllClearIconsFill');
  static const arrowRightFill =
      IconData(0xe06c, fontFamily: 'AllClearIconsFill');
  static const arrowLeftFill =
      IconData(0xe058, fontFamily: 'AllClearIconsFill');
  static const closeFill =
      IconData(0xe4f6, fontFamily: 'AllClearIconsFill');
  static const trashFill =
      IconData(0xe4a6, fontFamily: 'AllClearIconsFill');
  static const pencilFill =
      IconData(0xe3b4, fontFamily: 'AllClearIconsFill');
  static const shareFill =
      IconData(0xeaf0, fontFamily: 'AllClearIconsFill');
  static const copyFill =
      IconData(0xe1ca, fontFamily: 'AllClearIconsFill');
  static const playFill =
      IconData(0xe3d0, fontFamily: 'AllClearIconsFill');
  static const pauseFill =
      IconData(0xe39e, fontFamily: 'AllClearIconsFill');
  static const targetFill =
      IconData(0xe47c, fontFamily: 'AllClearIconsFill');
  static const crosshairFill =
      IconData(0xe1d6, fontFamily: 'AllClearIconsFill');
  static const metronomeFill =
      IconData(0xec8e, fontFamily: 'AllClearIconsFill');
  static const seatFill =
      IconData(0xeb8e, fontFamily: 'AllClearIconsFill');
  static const puzzleFill =
      IconData(0xe596, fontFamily: 'AllClearIconsFill');
  static const queueFill =
      IconData(0xe68e, fontFamily: 'AllClearIconsFill');
  static const cardFill =
      IconData(0xe1d2, fontFamily: 'AllClearIconsFill');
  static const pathFill =
      IconData(0xe39c, fontFamily: 'AllClearIconsFill');
  static const sparkleFill =
      IconData(0xe6a2, fontFamily: 'AllClearIconsFill');
  static const globeFill =
      IconData(0xe288, fontFamily: 'AllClearIconsFill');
  static const linkFill =
      IconData(0xe2e2, fontFamily: 'AllClearIconsFill');
  static const searchFill =
      IconData(0xe30c, fontFamily: 'AllClearIconsFill');
  static const eyeFill =
      IconData(0xe220, fontFamily: 'AllClearIconsFill');
  static const moonFill =
      IconData(0xe330, fontFamily: 'AllClearIconsFill');
  static const sunFill =
      IconData(0xe472, fontFamily: 'AllClearIconsFill');
  static const deviceFill =
      IconData(0xe1e0, fontFamily: 'AllClearIconsFill');
  static const refreshFill =
      IconData(0xe094, fontFamily: 'AllClearIconsFill');
  static const undoFill =
      IconData(0xe038, fontFamily: 'AllClearIconsFill');
  static const repeatFill =
      IconData(0xe3f6, fontFamily: 'AllClearIconsFill');
  static const sealCheckFill =
      IconData(0xe606, fontFamily: 'AllClearIconsFill');
  static const trophyFill =
      IconData(0xe67e, fontFamily: 'AllClearIconsFill');
  static const chartFill =
      IconData(0xe156, fontFamily: 'AllClearIconsFill');
  static const slidersFill =
      IconData(0xe434, fontFamily: 'AllClearIconsFill');
  static const listFill =
      IconData(0xeadc, fontFamily: 'AllClearIconsFill');
  static const moreFill =
      IconData(0xe1fe, fontFamily: 'AllClearIconsFill');
  static const musicFill =
      IconData(0xe340, fontFamily: 'AllClearIconsFill');
  static const baseballFill =
      IconData(0xe71a, fontFamily: 'AllClearIconsFill');
  static const schoolFill =
      IconData(0xe62c, fontFamily: 'AllClearIconsFill');
  static const bagFill =
      IconData(0xe416, fontFamily: 'AllClearIconsFill');
  static const filmFill =
      IconData(0xe8c2, fontFamily: 'AllClearIconsFill');
  static const trainFill =
      IconData(0xe496, fontFamily: 'AllClearIconsFill');
  static const heartFill =
      IconData(0xe2a8, fontFamily: 'AllClearIconsFill');
  static const starFill =
      IconData(0xe46a, fontFamily: 'AllClearIconsFill');
  static const bluetoothFill =
      IconData(0xe0da, fontFamily: 'AllClearIconsFill');
  static const fingerprintFill =
      IconData(0xe23e, fontFamily: 'AllClearIconsFill');
  static const shieldFill =
      IconData(0xe40c, fontFamily: 'AllClearIconsFill');
  static const paletteFill =
      IconData(0xe6c8, fontFamily: 'AllClearIconsFill');
  static const noteFill =
      IconData(0xe34c, fontFamily: 'AllClearIconsFill');
  static const codeFill =
      IconData(0xe1bc, fontFamily: 'AllClearIconsFill');
  static const headphonesFill =
      IconData(0xe2a6, fontFamily: 'AllClearIconsFill');
  static const downloadFill =
      IconData(0xe20c, fontFamily: 'AllClearIconsFill');
  static const sunriseFill =
      IconData(0xe5b6, fontFamily: 'AllClearIconsFill');
  static const eyeOffFill =
      IconData(0xe224, fontFamily: 'AllClearIconsFill');
  static const circleFill =
      IconData(0xe18a, fontFamily: 'AllClearIconsFill');
  static const expandFill =
      IconData(0xe0a6, fontFamily: 'AllClearIconsFill');
  static const confettiFill =
      IconData(0xe81a, fontFamily: 'AllClearIconsFill');
  static const squaresFill =
      IconData(0xe464, fontFamily: 'AllClearIconsFill');
  static const scissorsFill =
      IconData(0xeae0, fontFamily: 'AllClearIconsFill');
  static const lockFill =
      IconData(0xe308, fontFamily: 'AllClearIconsFill');
  static const countdownFill =
      IconData(0xed2c, fontFamily: 'AllClearIconsFill');
  static const sendFill =
      IconData(0xe398, fontFamily: 'AllClearIconsFill');
  static const stackFill =
      IconData(0xe466, fontFamily: 'AllClearIconsFill');
}

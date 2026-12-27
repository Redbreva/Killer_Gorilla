// What the shared browser test (BBCGameKit/Web/test.mjs) needs to know about this game.
export default {
  // How far the hero must have walked, in the game's units.
  stepRight: 50, stickRight: 60,
  // F8 offers only KEYS and JOYSTICK.
  mouse: false,
  // The folder its scores are kept in, which has no space.
  saves: 'KillerGorilla',
  // A barrel for the hero to jump over.
  beforeFiring: 'webGame.game.test_set(2, 95)',
  // Before the last life is lost, so that the game asks for initials.
  goodScore: 'webGame.game.test_set(0, 6000); webGame.game.test_set(1, 0)',
  // Every frame of the forty minutes: each stage in turn, in later and later rounds, with extra fireballs.
  keepGoing: `if (g.test_state(4) === 1) {
    if (i % 900 === 450) g.test_set(3, (i / 900 | 0) % 32);
    if (i % 1500 === 700) g.test_set(4, 0);
  }`,
};

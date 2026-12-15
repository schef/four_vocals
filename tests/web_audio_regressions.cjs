// Requires Playwright and Chromium. Run against a served Web export:
// NODE_PATH=/path/to/node_modules node tests/web_audio_regressions.cjs URL
const assert = require('node:assert/strict');
const { chromium } = require('playwright');

async function installAudioProbe(page) {
  await page.addInitScript(() => {
    window.audioEvents = [];
    window.songBuffers = [];
    window.outputProbes = [];
    const ids = new WeakMap();
    let nextId = 0;
    const record = (event, data = {}) => audioEvents.push({ event, ms: performance.now(), ...data });
    document.addEventListener('pointerdown', () => record('tap'), true);
    const createBuffer = AudioContext.prototype.createBuffer;
    AudioContext.prototype.createBuffer = function (channels, length, rate) {
      const buffer = createBuffer.call(this, channels, length, rate);
      ids.set(buffer, ++nextId);
      if (buffer.duration > 1) songBuffers.push(new WeakRef(buffer));
      record('buffer', { duration: buffer.duration });
      return buffer;
    };
    const start = AudioBufferSourceNode.prototype.start;
    AudioBufferSourceNode.prototype.start = function (...args) {
      record('start', {
        duration: this.buffer.duration, bufferId: ids.get(this.buffer),
        time: this.context.currentTime, rate: this.context.sampleRate, offset: args[1] || 0,
      });
      return start.apply(this, args);
    };
    const connect = AudioNode.prototype.connect;
    AudioNode.prototype.connect = function (destination, ...args) {
      if (destination instanceof AudioDestinationNode) {
        const probe = this.context.createAnalyser();
        connect.call(this, probe);
        outputProbes.push(probe);
      }
      return connect.call(this, destination, ...args);
    };
  });
}

async function playAndCheck(page, expectedTracks, expectedOffset = 0) {
  await page.evaluate(() => { audioEvents = []; });
  await page.touchscreen.tap(780, 370);
  await page.waitForFunction(count => audioEvents.filter(e => e.event === 'start' && e.duration > 1).length >= count, expectedTracks);
  const events = await page.evaluate(() => audioEvents);
  assert.equal(events.filter(e => e.event === 'buffer' && e.duration > 1).length, 0, 'Play must reuse prepared song buffers');
  const starts = events.filter(e => e.event === 'start' && e.duration > 1);
  assert.equal(starts.length, expectedTracks);
  assert(starts.every(e => Math.abs(e.offset - expectedOffset) < 0.001), 'All tracks must seek to the requested position');
  const spread = Math.max(...starts.map(e => e.time)) - Math.min(...starts.map(e => e.time));
  assert(spread <= 256 / starts[0].rate, 'Track starts should share the audio clock within two render quanta');
  const latency = starts[0].ms - events.find(e => e.event === 'tap').ms;
  assert(latency < 250, `Unexpected Play preparation delay: ${latency} ms`);
  await page.waitForTimeout(1000);
  const audible = await page.evaluate(() => outputProbes.some(probe => {
    const values = new Float32Array(probe.fftSize);
    probe.getFloatTimeDomainData(values);
    return values.some(value => Math.abs(value) > 0.001);
  }));
  assert(audible, 'Music output should be present after the button sound has ended');
  return { latency, bufferIds: starts.map(e => e.bufferId) };
}

async function run() {
  const browser = await chromium.launch({
    executablePath: process.env.CHROMIUM || '/usr/bin/chromium', headless: true,
    args: ['--no-sandbox', '--enable-unsafe-swiftshader'],
  });
  try {
    const page = await browser.newPage({ viewport: { width: 430, height: 850 }, hasTouch: true });
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    page.on('console', message => {
      if (message.type() === 'error' || message.text().includes('buffer reuse is unavailable')) errors.push(message.text());
    });
    await installAudioProbe(page);
    await page.goto(process.argv[2] || 'http://127.0.0.1:8768/');
    await page.waitForFunction(() => !document.querySelector('#status'), {}, { timeout: 90000 });
    const session = await page.context().newCDPSession(page);
    for (const [song, cardY] of [['Love', 240], ['Snowfall', 325]]) {
      await page.waitForTimeout(1000);
      await page.evaluate(() => { audioEvents = []; });
      await page.touchscreen.tap(200, cardY);
      await page.waitForFunction(() => audioEvents.filter(e => e.event === 'buffer' && e.duration > 1).length === 6);
      await page.setViewportSize({ width: 850, height: 430 });
      await page.waitForTimeout(2000);
      const first = await playAndCheck(page, 6);
      await page.touchscreen.tap(780, 370);
      await page.waitForTimeout(300);
      const replay = await playAndCheck(page, 6);
      assert.deepEqual(replay.bufferIds, first.bufferIds, 'Replaying must share the same AudioBuffers');
      await page.evaluate(() => { audioEvents = []; });
      await page.touchscreen.tap(60, 75);
      await page.waitForTimeout(300);
      assert.equal(await page.evaluate(() => audioEvents.filter(e => e.event === 'start' && e.duration > 1).length), 0, 'Toggling a voice must not restart tracks');
      await page.touchscreen.tap(780, 370);
      console.log(`${song}: first Play ${first.latency.toFixed(1)} ms, replay ${replay.latency.toFixed(1)} ms`);
      if (song === 'Snowfall') {
        await page.touchscreen.tap(780, 275); // Rehearsal A, bar 9.
        await page.waitForTimeout(500);
        await playAndCheck(page, 6, 24);
        await page.touchscreen.tap(780, 370);
        // Change speed while stopped, then verify every new speed is prepared.
        for (const speed of [0.8, 0.6, 1.2, 1.0]) {
          await page.evaluate(() => { audioEvents = []; });
          await page.touchscreen.tap(780, 85);
          await page.waitForFunction(() => audioEvents.filter(e => e.event === 'buffer' && e.duration > 1).length === 6);
          const result = await playAndCheck(page, 6, 24 / speed);
          console.log(`Snowfall ${speed * 100}%: Play ${result.latency.toFixed(1)} ms`);
          await page.touchscreen.tap(780, 370);
          await session.send('HeapProfiler.collectGarbage');
          assert.equal(await page.evaluate(() => songBuffers.filter(reference => reference.deref()).length), 6, 'Only the current speed should retain decoded song buffers');
        }
        // Intonation uses the same prepared samples and can be interrupted.
        await page.evaluate(() => { audioEvents = []; });
        await page.touchscreen.tap(780, 180);
        await page.waitForTimeout(300);
        assert.equal(await page.evaluate(() => audioEvents.filter(e => e.event === 'buffer' && e.duration > 1).length), 0, 'Intonation must reuse prepared audio');
        await playAndCheck(page, 6, 24);
        // Changing speed during playback must stop old sources, prepare the
        // new variant, and resume every track at a shared score position.
        await page.evaluate(() => { audioEvents = []; });
        await page.touchscreen.tap(780, 85);
        await page.waitForFunction(() => audioEvents.filter(e => e.event === 'start' && e.duration > 1).length === 6);
        const resumed = await page.evaluate(() => audioEvents.filter(e => e.event === 'start' && e.duration > 1));
        assert(resumed.every(event => event.offset === resumed[0].offset), 'Speed changes should resume all tracks together');
        assert(resumed[0].offset >= 30 && resumed[0].offset < 35, 'Speed changes should preserve the current score position');
        await page.touchscreen.tap(780, 370);
      }
      await page.touchscreen.tap(50, 15);
      await page.setViewportSize({ width: 430, height: 850 });
      await page.waitForTimeout(1000);
      await session.send('HeapProfiler.collectGarbage');
      assert.equal(await page.evaluate(() => songBuffers.filter(reference => reference.deref()).length), 0, 'Leaving a song must release decoded buffers, including old speeds');
    }
    assert.deepEqual(errors, [], 'Browser should have no audio errors');
    console.log('Web audio regression checks passed.');
  } finally { await browser.close(); }
}

run().catch(error => { console.error(error); process.exitCode = 1; });

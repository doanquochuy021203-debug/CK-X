jest.mock('redis', () => {
  const client = { isOpen: true, on: jest.fn(), set: jest.fn(), setEx: jest.fn(), get: jest.fn(), del: jest.fn() };
  return { createClient: () => client };
});
jest.mock('../src/utils/logger', () => ({ debug: jest.fn(), info: jest.fn(), error: jest.fn() }));

const client = require('redis').createClient();
const store = require('../src/utils/redisClient');

it.each([true, false])('keeps expiry consistent across session updates (untimed %s)', async untimed => {
  jest.clearAllMocks();
  const info = { config: untimed ? { untimed } : {} };
  client.get.mockResolvedValue(JSON.stringify(info));
  await store.persistExamInfo('a', info);
  await store.setCurrentExamId('a');
  await store.persistExamStatus('a', 'READY');
  await store.updateExamInfo('a', { ...info, events: { examStartTime: 1000 } });
  await store.updateExamStatus('a', 'EVALUATING');
  await store.persistExamResult('a', { totalScore: 100 });
  await store.updateExamStatus('a', 'EVALUATED');
  if (untimed) {
    expect(client.setEx).not.toHaveBeenCalled();
    expect(client.set).toHaveBeenCalledTimes(7);
  } else {
    expect(client.set).not.toHaveBeenCalled();
    expect(client.setEx).toHaveBeenCalledTimes(7);
    for (const [, ttl] of client.setEx.mock.calls) expect(ttl).toBe(3600000);
  }
  await store.deleteCurrentExamId();
  await store.deleteAllExamData('a');
  expect(client.del).toHaveBeenCalledWith('current-exam-id');
  expect(client.del.mock.calls.flat(2)).toEqual(expect.arrayContaining(['exam:info:a', 'exam:status:a', 'exam:result:a']));
});

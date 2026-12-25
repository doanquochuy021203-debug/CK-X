jest.mock('../src/utils/redisClient');
jest.mock('../src/services/jumphostService');
jest.mock('../src/services/metricService', () => ({ sendMetrics: jest.fn() }));

const { validateExamConfig } = require('../src/services/examService');

const kind = clusters => ({ lab: 'test', engine: 'kind', workerNodes: 2, clusters });
const c2 = extra => kind([{ name: 'cka-c2', workers: 1, cni: 'calico', ...extra }]);

describe('validateExamConfig', () => {
  it('accepts the untimed practice lab and rejects ambiguous timing settings', () => {
    const exercises = require('../assets/exams/cka/008/config.json');
    expect(validateExamConfig(exercises)).toBeNull();
    expect(validateExamConfig({ ...exercises, untimed: 'false' })).toMatch(/untimed/);
    expect(validateExamConfig(c2({ audit: true, controlPlanes: 3 }))).toMatch(/audit/);
  });

  it('keeps the cka-005 clusters config valid', () => {
    expect(validateExamConfig(kind([
      { name: 'cka-c1', workers: 2, cni: 'calico', addons: ['metrics-server', 'ingress-nginx', 'gateway-api', 'metallb'] },
      { name: 'cka-c2', workers: 1, cni: 'calico', addons: ['metrics-server'] },
      { name: 'cka-c3', workers: 0, cni: 'none' }
    ]))).toBeNull();
  });

  it('accepts a cka-007-like config with version, upgradeTarget and controlPlanes', () => {
    expect(validateExamConfig(kind([
      { name: 'cka-c1', workers: 2, cni: 'calico', addons: ['metrics-server', 'ingress-nginx', 'gateway-api', 'metallb'] },
      { name: 'cka-c2', workers: 1, cni: 'calico', version: 'v1.36.4', upgradeTarget: 'v1.37.0' },
      { name: 'cka-c3', workers: 1, cni: 'calico', controlPlanes: 3 }
    ]))).toBeNull();
  });

  it('accepts explicit defaults', () => {
    expect(validateExamConfig(c2({ version: 'v1.37.0', controlPlanes: 1 }))).toBeNull();
  });

  it('keeps a k3d config without engine valid', () => {
    expect(validateExamConfig({ lab: 'test', workerNodes: 2, questions: 'assessment.json' })).toBeNull();
  });

  it.each([
    ['version v1.38.0', { version: 'v1.38.0' }, 'cluster cka-c2 version must be one of v1.37.0, v1.36.4'],
    ['numeric version', { version: 136 }, 'cluster cka-c2 version must be one of v1.37.0, v1.36.4'],
    ['controlPlanes 2', { controlPlanes: 2 }, 'cluster cka-c2 controlPlanes must be 1 or 3'],
    ['string controlPlanes', { controlPlanes: '3' }, 'cluster cka-c2 controlPlanes must be 1 or 3'],
    ['controlPlanes 0', { controlPlanes: 0 }, 'cluster cka-c2 controlPlanes must be 1 or 3'],
    ['upgradeTarget without version', { upgradeTarget: 'v1.37.0' }, 'cluster cka-c2 upgradeTarget must be v1.37.0 and newer than version'],
    ['upgradeTarget with version v1.37.0', { version: 'v1.37.0', upgradeTarget: 'v1.37.0' }, 'cluster cka-c2 upgradeTarget must be v1.37.0 and newer than version'],
    ['upgradeTarget v1.38.0', { version: 'v1.36.4', upgradeTarget: 'v1.38.0' }, 'cluster cka-c2 upgradeTarget must be v1.37.0 and newer than version']
  ])('rejects %s', (_label, extra, message) => {
    expect(validateExamConfig(c2(extra))).toBe(message);
  });
});

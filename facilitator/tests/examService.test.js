jest.mock('fs');
jest.mock('../src/utils/redisClient');
jest.mock('../src/services/jumphostService');
jest.mock('../src/services/metricService', () => ({ sendMetrics: jest.fn() }));

const fs = require('fs');
const redisClient = require('../src/utils/redisClient');
const jumphostService = require('../src/services/jumphostService');
const examService = require('../src/services/examService');

describe('Exam Service configuration validation', () => {
  beforeEach(() => {
    jest.clearAllMocks();
    redisClient.getCurrentExamId.mockResolvedValue(null);
    fs.readFileSync.mockImplementation(() => JSON.stringify({
      lab: 'test', workerNodes: 2, questions: 'assessment.json'
    }));
    jumphostService.setupExamEnvironment.mockResolvedValue({ success: true });
  });

  it('rejects an unsupported engine without calling the jumphost or persisting exam state', async () => {
    fs.readFileSync.mockReturnValueOnce(JSON.stringify({ engine: 'unsupported', workerNodes: 1 }));
    const result = await examService.createExam({ assetPath: 'assets/exams/test' });
    expect(result).toMatchObject({ success: false, error: 'Invalid exam config' });
    expect(jumphostService.setupExamEnvironment).not.toHaveBeenCalled();
    expect(redisClient.persistExamInfo).not.toHaveBeenCalled();
  });

  it('rejects kind without clusters without calling the jumphost', async () => {
    fs.readFileSync.mockReturnValueOnce(JSON.stringify({ engine: 'kind', workerNodes: 1 }));
    const result = await examService.createExam({ assetPath: 'assets/exams/test' });
    expect(result).toMatchObject({ success: false, error: 'Invalid exam config' });
    expect(jumphostService.setupExamEnvironment).not.toHaveBeenCalled();
    expect(redisClient.persistExamInfo).not.toHaveBeenCalled();
  });

  it('ignores a submitted duration for a lab configured without a timer', async () => {
    fs.readFileSync.mockReturnValueOnce(JSON.stringify({ lab: 'practice', untimed: true }));
    const result = await examService.createExam({ assetPath: 'assets/exams/test', examDurationInMinutes: 120 });
    expect(result.success).toBe(true);
    const [, saved] = redisClient.persistExamInfo.mock.calls[0];
    expect(saved.untimed).toBe(true);
    expect(saved).not.toHaveProperty('examDurationInMinutes');
  });

  it('keeps a timed lab timed even if the client requests unlimited time', async () => {
    const result = await examService.createExam({ assetPath: 'assets/exams/test', untimed: true, examDurationInMinutes: 60 });
    expect(result.success).toBe(true);
    const [, saved] = redisClient.persistExamInfo.mock.calls[0];
    expect(saved).not.toHaveProperty('untimed');
    expect(saved.examDurationInMinutes).toBe(60);
  });
});

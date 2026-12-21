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
});

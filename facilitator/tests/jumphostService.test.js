/**
 * Tests for Jumphost Service
 * 
 * These tests verify that the jumphost service can properly
 * set up and clean up exam environments.
 */

const jumphostService = require('../src/services/jumphostService');
const sshService = require('../src/services/sshService');
const redisClient = require('../src/utils/redisClient');

// Mock dependencies
jest.mock('../src/services/sshService');
jest.mock('../src/utils/redisClient');
jest.mock('../src/services/remoteDesktopService', () => ({ restartVncSession: jest.fn().mockResolvedValue(true) }));

describe('Jumphost Service', () => {
  beforeEach(() => {
    // Clear all mocks before each test
    jest.clearAllMocks();
  });

  describe('setupExamEnvironment', () => {
    it('keeps the legacy command when engine is omitted', async () => {
      sshService.executeCommand.mockResolvedValueOnce({ exitCode: 0, stdout: 'ok', stderr: '' });
      await jumphostService.setupExamEnvironment('legacy-exam', 1);
      expect(sshService.executeCommand).toHaveBeenCalledWith('prepare-exam-env 1 legacy-exam');
    });

    it('keeps the legacy command for explicit k3d', async () => {
      sshService.executeCommand.mockResolvedValueOnce({ exitCode: 0, stdout: 'ok', stderr: '' });
      await jumphostService.setupExamEnvironment('k3d-exam', 2, { engine: 'k3d' });
      expect(sshService.executeCommand).toHaveBeenCalledWith('prepare-exam-env 2 k3d-exam');
    });

    it('encodes kind clusters as a single standard-base64 command argument', async () => {
      const clusters = [{ name: 'cka-c1', workers: 2, cni: 'calico', addons: ['metrics-server'] }];
      const encoded = Buffer.from(JSON.stringify(clusters)).toString('base64');
      expect(encoded).toBe('W3sibmFtZSI6ImNrYS1jMSIsIndvcmtlcnMiOjIsImNuaSI6ImNhbGljbyIsImFkZG9ucyI6WyJtZXRyaWNzLXNlcnZlciJdfV0=');
      sshService.executeCommand.mockResolvedValueOnce({ exitCode: 0, stdout: 'ok', stderr: '' });
      await jumphostService.setupExamEnvironment('kind-exam', 2, { engine: 'kind', clusters });
      expect(sshService.executeCommand).toHaveBeenCalledWith(`prepare-exam-env 2 kind-exam kind ${encoded}`);
    });

    it('should update exam status to PREPARING, execute the prepare command, and update status to READY on success', async () => {
      // Mock successful SSH command execution
      sshService.executeCommand.mockResolvedValueOnce({
        exitCode: 0,
        stdout: 'Environment prepared successfully',
        stderr: ''
      });

      // Call the function
      const result = await jumphostService.setupExamEnvironment('test-exam-id', 2);

      // Verify Redis status updates
      expect(redisClient.persistExamStatus).toHaveBeenCalledTimes(2);
      expect(redisClient.persistExamStatus).toHaveBeenNthCalledWith(1, 'test-exam-id', 'PREPARING');
      expect(redisClient.persistExamStatus).toHaveBeenNthCalledWith(2, 'test-exam-id', 'READY');

      // Verify SSH command execution
      expect(sshService.executeCommand).toHaveBeenCalledWith('prepare-exam-env 2 test-exam-id');

      // Verify result
      expect(result).toEqual({
        success: true,
        message: 'Exam environment prepared successfully',
        details: {
          stdout: 'Environment prepared successfully'
        }
      });
    });

    it('should handle command execution failure', async () => {
      // Mock failed SSH command execution
      sshService.executeCommand.mockResolvedValueOnce({
        exitCode: 1,
        stdout: '',
        stderr: 'Failed to prepare environment'
      });

      // Call the function
      const result = await jumphostService.setupExamEnvironment('test-exam-id');

      // Verify Redis status updates
      expect(redisClient.persistExamStatus).toHaveBeenCalledTimes(2);
      expect(redisClient.persistExamStatus).toHaveBeenNthCalledWith(1, 'test-exam-id', 'PREPARING');
      expect(redisClient.persistExamStatus).toHaveBeenNthCalledWith(2, 'test-exam-id', 'PREPARATION_FAILED');

      // Verify result
      expect(result).toEqual({
        success: false,
        error: 'Failed to prepare exam environment',
        details: {
          stdout: '',
          stderr: 'Failed to prepare environment',
          exitCode: 1
        }
      });
    });

    it('should handle unexpected errors', async () => {
      // Mock exception
      const error = new Error('Unexpected error');
      sshService.executeCommand.mockRejectedValueOnce(error);

      // Call the function
      const result = await jumphostService.setupExamEnvironment('test-exam-id');

      // Verify Redis status updates
      expect(redisClient.persistExamStatus).toHaveBeenCalledTimes(2);
      expect(redisClient.persistExamStatus).toHaveBeenNthCalledWith(1, 'test-exam-id', 'PREPARING');
      expect(redisClient.persistExamStatus).toHaveBeenNthCalledWith(2, 'test-exam-id', 'PREPARATION_FAILED');

      // Verify result
      expect(result).toEqual({
        success: false,
        error: 'Error preparing exam environment',
        message: 'Unexpected error'
      });
    });
  });

  describe('cleanupExamEnvironment', () => {
    it('should update exam status to CLEANING_UP, execute the cleanup command, and update status to COMPLETED on success', async () => {
      // Mock successful SSH command execution
      sshService.executeCommand.mockResolvedValueOnce({
        exitCode: 0,
        stdout: 'Environment cleaned up successfully',
        stderr: ''
      });

      // Call the function
      const result = await jumphostService.cleanupExamEnvironment('test-exam-id');

      // Verify Redis status updates
      expect(redisClient.persistExamStatus).toHaveBeenCalledTimes(2);
      expect(redisClient.persistExamStatus).toHaveBeenNthCalledWith(1, 'test-exam-id', 'CLEANING_UP');
      expect(redisClient.persistExamStatus).toHaveBeenNthCalledWith(2, 'test-exam-id', 'COMPLETED');

      // Verify SSH command execution
      expect(sshService.executeCommand).toHaveBeenCalledWith('cleanup-exam-env');

      // Verify result
      expect(result).toEqual({
        success: true,
        message: 'Exam environment cleaned up successfully',
        details: {
          stdout: 'Environment cleaned up successfully'
        }
      });
    });

    it('should handle command execution failure', async () => {
      // Mock failed SSH command execution
      sshService.executeCommand.mockResolvedValueOnce({
        exitCode: 1,
        stdout: '',
        stderr: 'Failed to clean up environment'
      });

      // Call the function
      const result = await jumphostService.cleanupExamEnvironment('test-exam-id');

      // Verify Redis status updates
      expect(redisClient.persistExamStatus).toHaveBeenCalledTimes(2);
      expect(redisClient.persistExamStatus).toHaveBeenNthCalledWith(1, 'test-exam-id', 'CLEANING_UP');
      expect(redisClient.persistExamStatus).toHaveBeenNthCalledWith(2, 'test-exam-id', 'CLEANUP_FAILED');

      // Verify result
      expect(result).toEqual({
        success: false,
        error: 'Failed to clean up exam environment',
        details: {
          stdout: '',
          stderr: 'Failed to clean up environment',
          exitCode: 1
        }
      });
    });
  });

  describe('evaluateExamOnJumphost', () => {
    it('persists question prompt metadata including machineHostname and context', async () => {
      sshService.executeCommand.mockResolvedValueOnce({
        exitCode: 0,
        stdout: 'ok',
        stderr: ''
      });
      redisClient.persistExamResult.mockResolvedValueOnce(true);
      redisClient.updateExamStatus.mockResolvedValueOnce(true);

      const questions = [
        {
          id: '1',
          namespace: 'hpa-lab',
          machineHostname: 'cka-c1',
          context: 'cka-c1',
          question: 'Fix the HPA in namespace `hpa-lab`.',
          concepts: ['TS-3', 'HPA'],
          verification: [
            {
              id: '1',
              description: 'HPA is ScalingActive=True',
              verificationScriptFile: 'q1_s1.sh',
              weightage: 5
            }
          ]
        }
      ];

      const result = await jumphostService.evaluateExamOnJumphost('eval-exam-1', questions);

      expect(result.success).toBe(true);
      expect(result.data.evaluationResults).toHaveLength(1);
      expect(result.data.evaluationResults[0]).toEqual({
        id: '1',
        namespace: 'hpa-lab',
        machineHostname: 'cka-c1',
        context: 'cka-c1',
        question: 'Fix the HPA in namespace `hpa-lab`.',
        concepts: ['TS-3', 'HPA'],
        verificationResults: [
          {
            id: '1',
            description: 'HPA is ScalingActive=True',
            validAnswer: true,
            weightage: 5,
            score: 5
          }
        ]
      });
      expect(redisClient.persistExamResult).toHaveBeenCalledWith(
        'eval-exam-1',
        expect.objectContaining({
          evaluationResults: [
            expect.objectContaining({
              id: '1',
              namespace: 'hpa-lab',
              machineHostname: 'cka-c1',
              context: 'cka-c1',
              question: 'Fix the HPA in namespace `hpa-lab`.',
              concepts: ['TS-3', 'HPA']
            })
          ]
        })
      );
    });
  });
}); 

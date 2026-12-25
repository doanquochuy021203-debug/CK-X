jest.mock('../src/utils/redisClient');
jest.mock('../src/services/jumphostService');
jest.mock('../src/services/metricService', () => ({ sendMetrics: jest.fn() }));

const fs = require('fs');
const path = require('path');
const { validateExamConfig } = require('../src/services/examService');
const { labs } = require('../assets/exams/labs.json');

const read = file => fs.readFileSync(path.join(__dirname, '..', file), 'utf8');
const prefetched = new Set(read('../kind-cluster/addons/images.txt')
  .split(/\r?\n/).map(line => line.trim()).filter(line => line && !line.startsWith('#'))
  .flatMap(image => [image, image.split('@')[0]]));

// Check literal image references in manifests and kubectl flags, excluding shell substitutions.
function checkImages(text) {
  const literals = /(?:\bimage["']?\s*:\s*|--image(?:=|\s+))["']?([a-z0-9][\w./:@-]*)(?=[\s"',}\]]|$)/g;
  for (const [, image] of text.matchAll(literals)) {
    const repository = image.includes('/') ? image : 'library/' + image;
    const full = repository.split('/')[0].includes('.') ? repository : 'docker.io/' + repository;
    expect(full).toMatch(/:[\w.-]+$/);
    expect(full).not.toMatch(/:latest(@|$)/);
    expect(prefetched).toContain(full);
  }
}

describe.each([
  { id: '009', maintenance: ['4', '13'], addons: ['metrics-server', 'ingress-nginx'] },
  { id: '010', maintenance: ['10'], addons: ['metrics-server'] }
])('cka-$id mock exam', ({ id, maintenance, addons }) => {
  const lab = 'cka-' + id;
  const assetPath = 'assets/exams/cka/' + id;
  const config = JSON.parse(read(assetPath + '/config.json'));
  const { questions } = JSON.parse(read(assetPath + '/' + config.questions));
  const scripts = assetPath + '/scripts/';

  it('registers a timed two-hour KIND exam with a matching answer file', () => {
    const entries = labs.filter(entry => entry.id === lab);
    expect(entries).toHaveLength(1);
    expect(entries[0]).toMatchObject({ assetPath, category: 'CKA', examDurationInMinutes: 120 });
    expect(entries[0].warmUpTimeInSeconds).toBeGreaterThan(0);
    expect(entries[0].untimed).toBeFalsy();
    expect(validateExamConfig(config)).toBeNull();
    expect(config).toMatchObject({
      lab, engine: 'kind', totalMarks: 100, examDurationInMinutes: 120,
      lowScore: 50, mediumScore: 66, highScore: 85,
      answers: assetPath + '/answers.md', questions: 'assessment.json'
    });
    expect(config.untimed).toBeFalsy();
    expect(read(config.answers)).toMatch(/\S/);
  });

  it('isolates node maintenance from the audited workload cluster', () => {
    const workloads = config.clusters.find(cluster => cluster.name === 'cka-c1');
    expect(workloads).toMatchObject({ audit: true, cni: 'calico', addons: expect.arrayContaining(addons) });
    expect(config.clusters.map(cluster => cluster.name)).toContain('cka-c2');
    for (const q of questions) {
      expect(q.context).toBe(maintenance.includes(q.id) ? 'cka-c2' : 'cka-c1');
      expect(q.machineHostname).toBe(q.context);
    }
  });

  it('provides setup and scored verification for all 15 questions', () => {
    const setups = fs.readdirSync(path.join(__dirname, '..', scripts, 'setup'))
      .map(file => /^q0*(\d+)_setup\.sh$/.exec(file)?.[1]).filter(Boolean);
    const ids = Array.from({ length: 15 }, (_, i) => String(i + 1));
    expect(questions.map(q => q.id)).toEqual(ids);
    expect(setups.sort()).toEqual(ids.sort());
    for (const q of questions) {
      expect(q.verification.length).toBeGreaterThan(0);
      expect(new Set(q.verification.map(step => step.id)).size).toBe(q.verification.length);
      for (const step of q.verification) {
        expect(step.weightage).toBeGreaterThan(0);
        expect(step.expectedOutput).toBe('0');
        expect(step.verificationScriptFile).toMatch(/^[\w-]+\.sh$/);
        expect(read(scripts + 'validation/' + step.verificationScriptFile)).toMatch(/\S/);
      }
    }
  });

  it('allocates 100 marks within the blueprint ranges by primary competency', () => {
    const targets = { TS: 30, CA: 25, SN: 20, WL: 15, STO: 10 };
    const marks = { TS: 0, CA: 0, SN: 0, WL: 0, STO: 0 };
    for (const q of questions) {
      const primary = q.concepts[0];
      expect(primary).toMatch(/^(TS-[1-5]|CA-[1-8]|SN-[1-6]|WL-[1-5]|STO-[1-3])$/);
      marks[primary.split('-')[0]] += q.verification.reduce((sum, step) => sum + step.weightage, 0);
    }
    expect(Object.values(marks).reduce((sum, score) => sum + score, 0)).toBe(config.totalMarks);
    for (const [domain, target] of Object.entries(targets)) {
      expect(Math.abs(marks[domain] - target)).toBeLessThanOrEqual(3);
    }
  });

  it('ships LF shell scripts and uses pinned, prefetched workload images', () => {
    checkImages(read(config.answers));
    for (const dir of ['', 'setup/', 'validation/']) {
      const files = fs.readdirSync(path.join(__dirname, '..', scripts, dir));
      for (const file of files.filter(name => name.endsWith('.sh'))) {
        const script = read(scripts + dir + file);
        expect(script).not.toContain('\r');
        checkImages(script);
      }
    }
  });
});

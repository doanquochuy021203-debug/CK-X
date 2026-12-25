import { renderQuestionPromptBlock } from './components/question-service.js';
import { setupInlineCodeCopy } from './components/clipboard-service.js';

function bootstrap() {
    // DOM elements
    const pageLoader = document.getElementById('pageLoader');
    const errorMessage = document.getElementById('errorMessage');
    const errorText = document.getElementById('errorText');
    const retryButton = document.getElementById('retryButton');
    const answersContent = document.getElementById('answersContent');
    const examIdElement = document.getElementById('examId');
    const markdownContent = document.getElementById('markdownContent');
    const backToResultsBtn = document.getElementById('backToResultsBtn');
    const toggleAllPromptsBtn = document.getElementById('toggleAllPromptsBtn');
    const codeResizeObserver = new ResizeObserver(entries => {
        for (const { target } of entries) {
            if (target.scrollWidth > target.clientWidth) {
                target.tabIndex = 0;
            } else {
                target.removeAttribute('tabindex');
            }
        }
    });
    
    // Variables
    let currentExamId = null;
    
    function syncToggleAllPromptsButton() {
        if (!toggleAllPromptsBtn) return;
        const promptElements = Array.from(markdownContent.querySelectorAll('details.question-prompt'));
        if (promptElements.length === 0) {
            toggleAllPromptsBtn.style.display = 'none';
            return;
        }
        toggleAllPromptsBtn.style.display = 'inline-flex';
        const anyOpen = promptElements.some((el) => el.open);
        toggleAllPromptsBtn.innerHTML = anyOpen
            ? '<i class="fas fa-eye-slash"></i> Hide All Prompts'
            : '<i class="fas fa-eye"></i> Show All Prompts';
    }
    
    // Initialize
    function init() {
        setupInlineCodeCopy();
        
        // Get exam ID from URL
        currentExamId = getExamIdFromUrl();
        
        if (!currentExamId) {
            showError('No exam ID provided. Please return to the results page.');
            return;
        }
        
        // Update exam ID display
        examIdElement.textContent = `Exam ID: ${currentExamId}`;
        
        // Fetch answers
        fetchAnswers(currentExamId);
        
        // Setup event listeners
        backToResultsBtn.addEventListener('click', goBackToResults);
        retryButton.addEventListener('click', () => fetchAnswers(currentExamId));
        
        if (toggleAllPromptsBtn) {
            toggleAllPromptsBtn.addEventListener('click', () => {
                const promptElements = Array.from(markdownContent.querySelectorAll('details.question-prompt'));
                const anyOpen = promptElements.some((el) => el.open);
                promptElements.forEach((el) => {
                    el.open = !anyOpen;
                });
                syncToggleAllPromptsButton();
            });
        }
        
        // `toggle` on <details> does not bubble, so listen in capture phase
        markdownContent.addEventListener('toggle', (event) => {
            if (event.target && event.target.matches && event.target.matches('details.question-prompt')) {
                syncToggleAllPromptsButton();
            }
        }, true);
    }
    
    // Get exam ID from URL
    function getExamIdFromUrl() {
        const urlParams = new URLSearchParams(window.location.search);
        return urlParams.get('id');
    }
    
    // Go back to results page
    function goBackToResults() {
        if (currentExamId) {
            window.location.href = `/results.html?id=${currentExamId}`;
        } else {
            window.location.href = '/';
        }
    }
    
    // Show error message
    function showError(message) {
        pageLoader.style.display = 'none';
        errorText.textContent = message;
        errorMessage.style.display = 'block';
        answersContent.style.display = 'none';
    }
    
    // Fetch answers and questions from API
    function fetchAnswers(examId) {
        // Show loader
        pageLoader.style.display = 'flex';
        errorMessage.style.display = 'none';
        answersContent.style.display = 'none';
        
        const answersPromise = fetch(`/facilitator/api/v1/exams/${examId}/answers`)
            .then(response => {
                if (!response.ok) {
                    throw new Error(`HTTP error! Status: ${response.status}`);
                }
                return response.text(); // Get raw text (Markdown content)
            });
        
        const questionsPromise = fetch(`/facilitator/api/v1/exams/${examId}/questions`)
            .then(r => (r.ok ? r.json() : null))
            .catch(() => null);
        
        Promise.all([answersPromise, questionsPromise])
            .then(([markdownText, questionsData]) => {
                // Render markdown first so hljs only runs on answer code blocks
                renderMarkdown(markdownText);
                
                // Inject question prompts after heading rendering
                injectQuestionPrompts(questionsData && questionsData.questions);
                
                // Hide loader and show content
                pageLoader.style.display = 'none';
                answersContent.style.display = 'block';
            })
            .catch(error => {
                console.error('Error fetching answers:', error);
                showError(`Failed to load answers: ${error.message}`);
            });
    }
    
    // Render markdown content
    function renderMarkdown(markdownText) {
        // Configure marked options
        marked.setOptions({
            highlight: function(code, lang) {
                if (hljs.getLanguage(lang)) {
                    return hljs.highlight(code, { language: lang }).value;
                } else {
                    return hljs.highlightAuto(code).value;
                }
            },
            breaks: true,
            gfm: true
        });
        
        // Convert markdown to HTML
        const htmlContent = marked.parse(markdownText);
        
        // Set content
        codeResizeObserver.disconnect();
        markdownContent.innerHTML = htmlContent;
        
        // Apply syntax highlighting to code blocks
        markdownContent.querySelectorAll('pre code').forEach((block) => {
            hljs.highlightElement(block);
            codeResizeObserver.observe(block);
        });
    }
    
    // Inject matching question prompts right after each question's <h2> heading
    function injectQuestionPrompts(questions) {
        if (!Array.isArray(questions) || questions.length === 0) {
            syncToggleAllPromptsButton();
            return;
        }
        
        const questionsById = new Map();
        questions.forEach(q => {
            questionsById.set(String(q.id), q);
        });
        
        const insertedIds = new Set();
        const headingRegex = /^(?:Question\s+|Q)?(\d+)(?:[:.\s—–-]|$)/i;
        
        markdownContent.querySelectorAll('h2').forEach(h2 => {
            const match = h2.textContent.trim().match(headingRegex);
            if (!match) return;
            const id = match[1];
            if (!questionsById.has(id) || insertedIds.has(id)) return;
            
            const promptHtml = renderQuestionPromptBlock(questionsById.get(id), {
                summaryLabel: 'Question Prompt',
                open: true,
                className: 'question-prompt answer-question-prompt'
            });
            if (promptHtml) {
                insertedIds.add(id);
                h2.insertAdjacentHTML('afterend', promptHtml);
            }
        });
        
        syncToggleAllPromptsButton();
    }
    
    // Start the application
    init();
}

if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', bootstrap);
} else {
    bootstrap();
}

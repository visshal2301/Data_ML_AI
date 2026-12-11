# Level 2 Notes - Recommended Reading Roadmap

This guide turns the PDFs in this folder into a learning sequence. Follow the stages in order the first time through. Do not try to read every PDF cover to cover: use the overview notes for orientation, the focused notes for learning, and the interview PDFs for revision after you have built something.

## How to study each topic

Use this four-pass pattern for every subject:

1. **Preview (10-15 min):** scan headings, diagrams, examples, and the end of the PDF. Write down 3 questions you want answered.
2. **Learn (one or two focused sessions):** read the relevant sections. Summarize the idea in your own words; do not copy whole paragraphs.
3. **Practice (same day):** run a small example or explain the idea aloud without the PDF. Save code and notes in a separate practice folder.
4. **Recall (next day and one week later):** answer your 3 questions from memory, then revisit only the parts you missed.

For each topic, keep a one-page note with: **what it is, why it is used, how it works, a small example, common failure modes, and links/prerequisites**. Mark a topic complete only after you can explain it and do a small exercise without following the PDF line by line.

## Stage 1 - Programming and working tools

Read:

1. `Python.pdf`
2. `GIT.pdf`
3. `MY SQL PART 1.pdf`, then `MY SQL PART 2.pdf`
4. `DSA.pdf` (focus on arrays/lists, dictionaries/maps, stacks, queues, trees, graphs, complexity, and common searching/sorting patterns)

**Practice gate:** write a small Python program that reads data, transforms it, and saves results; use Git commits to track it; query a small SQL table; explain the time cost of a simple search.

## Stage 2 - AI and machine-learning foundations

Read in this order:

1. `Artificial intelligence.pdf` for vocabulary and the broad map.
2. `Data Science.pdf` for data preparation, exploration, and evaluation basics.
3. `Machine Learning.pdf` for supervised/unsupervised learning, train/validation/test splits, metrics, and overfitting.
4. `Deep Learning.pdf` for neural networks, loss, optimization, and training.
5. `NLP.pdf` for text representation and language-task foundations.

Use `Complete Artificial Intelligence.pdf` as a reference or a broad second pass. It is 51 pages and may repeat other material, so do not read it before the focused foundations unless you want a survey.

**Practice gate:** train or inspect one small model, choose an appropriate metric, and explain how a data leak or overfit model can give misleading results.

## Stage 3 - Transformers and language models

Read:

1. `Transformer Architecture.pdf`
2. `LLMs.pdf`
3. `Lora.pdf` (after you understand model training and fine-tuning)

Focus on tokens, embeddings, attention, context windows, inference, prompting, fine-tuning, and the difference between model knowledge and retrieved information.

**Practice gate:** explain the path from input text to generated tokens and compare prompting, retrieval, and fine-tuning for a sample task.

## Stage 4 - Retrieval-augmented generation

Read:

1. `RAG.pdf` for the end-to-end idea.
2. `RAG and Vector Database.pdf` for embeddings, similarity search, and indexing.
3. `Langchain.pdf` to implement a retrieval pipeline with LangChain.
4. `LamaIndex.pdf` as an alternative framework; compare its abstractions with LangChain rather than learning both at once.
5. `RAG Project Structure and code (1).pdf` while building a small project.
6. `LLM Evaluation .pdf` to evaluate retrieval and generated answers.

**Practice gate:** build a small RAG app over a few documents. Inspect retrieved chunks, preserve source metadata, test questions that are not answered by the documents, and record retrieval and answer quality separately.

## Stage 5 - Agents and tool-using workflows

Read:

1. `Agentic AI.pdf` for the overall idea and terminology.
2. `Agents Intelligence.pdf` for agent behavior and capabilities.
3. `AI Agent Reasoning.pdf` for planning and reasoning patterns.
4. `AI Agents Architecture .pdf` for agent components and system structure. The file `AI Agents Architecture  (1).pdf` is an exact duplicate; read either copy once.
5. `Agent to Agent Protocol .pdf` for communication between agents/systems.
6. `MCP.pdf` for connecting models to external tools and context.
7. `Langgraph.pdf` for stateful, controlled workflows.
8. `Crew AI.pdf` and `N8n+AI.pdf` as framework/platform examples after you understand the underlying patterns.
9. `Multi Agent.pdf` last in this stage; multi-agent systems add coordination and failure modes, so first become comfortable with a single agent.

**Practice gate:** start with one model and one narrowly defined tool. Add state and additional steps only when the simpler workflow cannot meet the need. Log tool inputs/outputs and test failure, timeout, and invalid-input paths.

## Stage 6 - Safety, evaluation, and production systems

Read:

1. `AI Guardrail.pdf` for input/output checks and safe tool boundaries.
2. `LLM Evaluation .pdf` again while evaluating your RAG or agent project.
3. `LLMOps.pdf` for operating LLM applications.
4. `Mlops.pdf` for the broader model lifecycle and deployment practices.
5. `AI Systems Design .pdf`, then `System Design.pdf` for architecture trade-offs and interview-style system design.
6. `AWS.pdf` and `Kubernetive .pdf` when your project needs cloud or container deployment. These are not prerequisites for learning RAG or agents.

**Practice gate:** document your system diagram, data flow, secrets handling, latency/cost limits, monitoring, evaluation, and recovery plan.

## Stage 7 - Revision and interview preparation

Use these after the matching topics above, not as the first way to learn them:

- `Machine Learning 200 Interview Questions .pdf`
- `AI Engineers 200 interviews questions answered .pdf`
- `AI Interview Questions Answer.pdf`
- `AI Interview Questions Part 2.pdf`
- `GEN AI interview Q&A (2).pdf`
- `RAG Interview Q&A.pdf`

Attempt each question before reading the answer. Tag each miss by topic, revisit the original learning PDF, then retry the question a few days later. Prioritize clear explanations and project examples over memorizing answers.

## Optional / unclear-title notes

- `Pattern 1.pdf`: inspect its contents and file it under the stage it supports; its filename alone does not reveal the subject.
- `Complete Artificial Intelligence.pdf`: use as a survey/reference across Stages 2-3, not as a substitute for exercises.
- `AI Systems Design .pdf` and `System Design.pdf`: skim for overlap, then use the one with the clearest examples for your current goal.

## Suggested weekly rhythm

- **4 study sessions:** learn one focused topic and make a short summary.
- **1 build session:** apply the week's ideas to one evolving project.
- **1 recall session:** answer questions from memory and revisit weak sections.
- **1 rest/catch-up day:** keep the pace sustainable.

Keep one project throughout the sequence: begin with a Python data utility, turn it into a document-search/RAG app, add a constrained tool workflow, and finish with evaluation and deployment notes. This makes the PDFs connect to one another instead of becoming isolated reading.

## Completion checklist

- [ ] I can explain the topic without reading a script.
- [ ] I completed a small exercise and saved the result.
- [ ] I can name at least two limitations or failure modes.
- [ ] I revisited the topic from memory the next day and one week later.
- [ ] I can connect the topic to the project I am building.

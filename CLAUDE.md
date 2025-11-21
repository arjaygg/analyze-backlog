# Claude Code Documentation

This project uses standardized agent documentation to help AI assistants understand the codebase and conventions.

## Primary Documentation

Please refer to these files for complete project information:

- **[AGENTS.md](./AGENTS.md)** - Complete agent guidelines including:
  - Architecture decisions (TOON vs JSON)
  - Script design principles
  - Project structure
  - Code style and patterns
  - Known limitations
  - Common pitfalls to avoid
  - Configuration templates

- **[docs/README.md](./docs/README.md)** - Documentation index with:
  - Quick start guide
  - Document structure and navigation
  - Key findings summary
  - Usage instructions for different roles
  - Data sources and confidence levels

## Quick Start for Claude

1. Read `AGENTS.md` for architecture and patterns
2. Review `docs/README.md` for project overview
3. Check `docs/METHODOLOGY.md` for detailed processes
4. Use `docs/QUICK_REFERENCE.md` for commands

## Key Guidelines

- **NEVER hardcode**: Read from TOON config files
- **NO script proliferation**: Consolidate, don't create new scripts
- **TOON for config**: Use for input configuration and LLM summaries
- **JSON for APIs**: Keep API responses in native format
- **Professional tone**: Factual documentation, no emotional language

---

**For complete guidelines and patterns, see [AGENTS.md](./AGENTS.md)**

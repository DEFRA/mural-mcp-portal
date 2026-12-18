import { globalIgnores } from 'eslint/config'
import neostandard from 'neostandard'

export default [
  // neostandard 0.14 scopes `ignores` to its own config objects, so apply the
  // .gitignore entries as global ignores to keep build output and coverage out
  globalIgnores(neostandard.resolveIgnoresFromGitignore()),
  ...neostandard({
    env: ['node', 'vitest'],
    noJsx: true
  })
]

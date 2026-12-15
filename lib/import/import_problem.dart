/// Why a recipe couldn't be brought in, in the words the app shows.
enum ImportProblem {
  notALink('Link not valid'),
  offline('Can’t reach the site. Check your connection.'),
  missing('Page not found'),
  refused('This site blocks apps. Open the page to save the recipe.'),
  noRecipe('No recipe found on this page'),
  badFile('Can’t read the file. Choose a PDF, Word, text or web page file.'),
  lockedFile('This PDF has a password. Save a copy without one, then try again.'),
  picturesOnly('This file only has pictures, with no text to read. Write the recipe instead.'),
  noRecipeInFile('No recipe found in this file');

  const ImportProblem(this.message);
  final String message;

  /// Whether opening the page in the app's browser could still work.
  bool get canBrowse => this == refused || this == noRecipe;
}

class ImportException implements Exception {
  const ImportException(this.problem);
  final ImportProblem problem;

  @override
  String toString() => problem.message;
}

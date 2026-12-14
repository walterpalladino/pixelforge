class_name LoadResult
extends RefCounted
## What reading a document file gave: the document, or why there is none, plus
## warnings about anything that was left out or repaired.

var document: Document = null
var error: String = ""
var warnings: Array[String] = []


static func success(loaded: Document) -> LoadResult:
	var result: LoadResult = LoadResult.new()
	result.document = loaded
	return result


static func failure(problem: String) -> LoadResult:
	var result: LoadResult = LoadResult.new()
	result.error = problem
	return result


func is_ok() -> bool:
	return document != null and error.is_empty()

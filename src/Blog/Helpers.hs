-- | Pure (or nearly pure) helpers used by the site generator.
module Blog.Helpers
  ( AdjPostMap,
    blogPageForPageNumber,
    buildAdjacentPostsMap,
  )
where

import Data.Map.Strict qualified as Map
import Hakyll (Identifier, fromFilePath)

blogPageForPageNumber :: Int -> Identifier
blogPageForPageNumber index = fromFilePath $ (if index == 1 then "" else show index ++ "/") ++ "index.html"

type AdjPostMap = Map.Map Identifier Identifier

buildAdjacentPostsMap :: [Identifier] -> (AdjPostMap, AdjPostMap)
buildAdjacentPostsMap posts =
  let buildMap :: [Identifier] -> [Identifier] -> AdjPostMap
      buildMap [] _ = Map.empty
      buildMap _ [] = Map.empty
      buildMap (k : ks) (v : vs) = Map.insert k v $ buildMap ks vs
   in (buildMap (tail posts) posts, buildMap posts (tail posts))

module Main (main) where

import Blog.Helpers
import Data.Map.Strict qualified as Map
import Hakyll (defaultConfiguration, fromFilePath, inMemoryCache, previewPort, providerDirectory, toFilePath)
import Test.Tasty (defaultMain, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))

main :: IO ()
main =
  defaultMain $
    testGroup
      "Blog.Helpers"
      [ testCase "blogPageForPageNumber: first page is index.html" $
          toFilePath (blogPageForPageNumber 1) @?= "index.html",
        testCase "blogPageForPageNumber: later pages are in a subdirectory" $
          toFilePath (blogPageForPageNumber 3) @?= "3/index.html",
        testCase "buildAdjacentPostsMap: links neighbours" $
          let [a, b, c] = map fromFilePath ["a", "b", "c"]
              (prev, next) = buildAdjacentPostsMap [a, b, c]
           in (Map.toList prev, Map.toList next)
                @?= ([(b, a), (c, b)], [(a, b), (b, c)]),
        testCase "sortIdentifiersByDate: newest first, by filename date" $
          map toFilePath (sortIdentifiersByDate (map fromFilePath ["posts/x/2020-01-02-b.markdown", "posts/2021-03-04-c.markdown", "posts/y/2019-12-31-a.markdown"]))
            @?= ["posts/2021-03-04-c.markdown", "posts/x/2020-01-02-b.markdown", "posts/y/2019-12-31-a.markdown"],
        testCase "teaserFromBody: stops at the more marker" $
          teaserFromBody "<p>Hello <strong>there</strong></p><!-- more --><p>Hidden</p>" @?= "Hello there",
        testCase "teaserFromBody: truncates to 60 words" $
          length (words (teaserFromBody (unwords (replicate 100 "word")))) @?= 60,
        testCase "hakyllConfigFromLookup: no variables gives the defaults" $ do
          let config = hakyllConfigFromLookup (const Nothing)
          providerDirectory config @?= providerDirectory defaultConfiguration
          inMemoryCache config @?= inMemoryCache defaultConfiguration,
        testCase "hakyllConfigFromLookup: overrides from variables" $ do
          let env = (`lookup` [("HAKYLL_PROVIDER_DIRECTORY", "src-dir"), ("HAKYLL_IN_MEMORY_CACHE", "false"), ("HAKYLL_PREVIEW_PORT", "9000")])
              config = hakyllConfigFromLookup env
          providerDirectory config @?= "src-dir"
          -- Existing behaviour, kept as-is: "false" yields True,
          -- contrary to the comment in hakyllConfigFromLookup.
          inMemoryCache config @?= True
          previewPort config @?= 9000
      ]

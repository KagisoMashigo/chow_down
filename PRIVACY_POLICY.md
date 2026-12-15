# Chow Down: Privacy Policy

Chow Down is an open source app for Android and iPhone made by Kagiso Mashigo. The source code is
on GitHub.

## What stays on your phone

Your recipes, photos, notes, shopping list, timers and settings are kept on your phone. Nothing
about how you use the app is collected: there are no analytics, no crash reports and no ads.

## If you sign in

Signing in is optional. If you do, your email address (or your Google account's email, if you
continue with Google) is kept by Firebase Authentication, and a copy of your recipes is kept in
Cloud Firestore so they can be restored and synced between your phones. Both are services of
Google, run under [Firebase's privacy terms](https://firebase.google.com/support/privacy). Your
photos and shopping list are not uploaded. Only your account can read your recipes.

You can delete your account in the app (You, then Account). That deletes the account and the copy
of your recipes kept in the cloud. The recipes on your phone stay until you remove the app.

## Other services the app contacts

- **Recipe websites.** When you add a recipe from a link, your phone asks that website for the page
  directly, as a browser would. When you open a page in the app's browser, that website's own
  privacy policy and cookies apply.
- **TheMealDB.** The Discover tab asks [TheMealDB](https://www.themealdb.com) for dishes, including
  what you type into its search.

Neither is sent anything about you beyond what any web request carries (such as your IP address).

## Notifications

Timers use notifications scheduled on your phone. Nothing is sent from a server.

## Questions

If you find a security problem, or have a question about how the app treats your privacy, please
send an email or start a discussion on GitHub.

Kagiso Mashigo
testerkagiso@gmail.com

## Open source licences

Chow Down is built with open source packages and fonts. [Read their licences](LICENCES.txt).

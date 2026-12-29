// apps/macos/App/ErrorText.swift (envsurance)
import EnvsuranceCore
import Foundation

/// The words for every error the app shows: errors stay enums until they reach the screen.
enum ErrorText {
    static func of(_ error: any Error) -> LocalizedStringResource {
        switch error {
        case let problem as AppProblem:
            return of(problem)
        case let failure as BackupError:
            return of(failure)
        case let failure as AgeError:
            return of(failure)
        case let failure as RestoreError:
            return of(failure)
        case let failure as PasskeyError:
            return of(failure)
        case let failure as KeySlotError:
            return of(failure)
        case let failure as ScanError:
            switch failure {
            case .missingFolder(let path):
                return "Envsurance can't find \(Home.display(path)). Add it again under Folders."
            case .unreadableFolder(let path):
                return "Envsurance can't read \(Home.display(path)). Add it again under Folders."
            }
        case let failure as SettingsError:
            switch failure {
            case .unreadable, .newerVersion:
                return "Envsurance can't read its settings."
            case .notSaved(let reason):
                return "Envsurance couldn't save its settings: \(reason)"
            }
        default:
            return "Something went wrong: \(error.localizedDescription)"
        }
    }

    private static func of(_ problem: AppProblem) -> LocalizedStringResource {
        switch problem {
        case .noDestination:
            return "Choose where backups go, under Where and when."
        case .noKey:
            return "Envsurance has no key yet. Finish setup first."
        case .backupRunning:
            return "A backup is running. Try again when it has finished."
        case .folderGone(let path):
            return "Envsurance can't find \(Home.display(path)) any more. Add it again."
        case .folderNotKept(let path):
            return "macOS didn't let Envsurance keep access to \(Home.display(path)). Try adding it again."
        case .policyNotSaved:
            return "The policy PDF couldn't be saved."
        case .copiesGone:
            return """
                The stashed copies aren't there any more. To get the old files back, restore the backup marked \
                Before a restore.
                """
        }
    }

    private static func of(_ failure: BackupError) -> LocalizedStringResource {
        switch failure {
        case .noFolders:
            return "Add a folder to back up first."
        case .missingFolder(let path):
            return "The folder \(Home.display(path)) is gone. Add it again under Folders."
        case .unreadableFolder(let path):
            return "Envsurance can't read \(Home.display(path)). Add it again under Folders."
        case .nothingToBackUp:
            return "There's nothing to back up: no file matches what you chose, or you left every one out."
        case .snapshotFolderNotWritable(let path):
            return "Envsurance can't write to \(Home.display(path)). Choose the folder again under Where and when."
        case .snapshotExists:
            return "A backup from this second is already there. Try again in a moment."
        case .compressionFailed:
            return "Compressing the backup failed."
        case .encryption(let failure):
            return of(failure)
        case .notPostQuantum:
            return "The backup wasn't kept, because its encryption wasn't post quantum."
        case .notSaved(let reason):
            return "The backup couldn't be saved: \(reason)"
        case .notSavedFirst(let path):
            return """
                Envsurance couldn't save the current version of \(Home.display(path)) first, so nothing was replaced. \
                Leave that file out, or restore to a new folder.
                """
        }
    }

    private static func of(_ failure: AgeError) -> LocalizedStringResource {
        switch failure {
        case .missingTool, .couldNotStart:
            return "Envsurance's encryption tool is missing or won't start. Reinstall the app."
        case .failed(let message):
            return "The encryption tool stopped: \(message)"
        case .stopped(_, let signal):
            return "macOS stopped Envsurance's encryption tool (signal \(String(signal))). Reinstall the app."
        case .unexpectedOutput:
            return "The encryption tool answered in a way Envsurance doesn't recognize."
        case .notPostQuantum:
            return "That key isn't post quantum, so Envsurance won't use it."
        case .classicKey:
            return "That's a classic age key. Envsurance uses post quantum keys only, so make a new key here."
        case .invalidKey:
            return "That isn't a key Envsurance can use. Check that you copied the whole key."
        case .wrongKey:
            return """
                That key doesn't open this backup. It opens with the key its Mac used when it was saved, so a backup \
                from before a reset takes the key from before.
                """
        }
    }

    private static func of(_ failure: PasskeyError) -> LocalizedStringResource {
        switch failure {
        case .canceled:
            return "The passkey sheet was closed. Nothing changed."
        case .unavailable:
            return "This copy of Envsurance isn't signed for passkeys. The copy from envsurance.com or Homebrew is."
        case .noSecret:
            return """
                That passkey can't seal a key: its passkey app doesn't offer what Envsurance needs. Use iCloud \
                Keychain or a security key, and delete the passkey you just made in its app.
                """
        case .alreadyAdded:
            return """
                That passkey app or security key already has a passkey for this key. Choose another one under More \
                Options, or remove that passkey here first and add it again.
                """
        case .failed(let reason):
            return "macOS didn't finish with the passkey: \(reason)"
        case .noSlot:
            return "That passkey has no slot in this backup folder. Use another passkey or your key."
        case .otherKey:
            return "That key isn't the one this Mac's backups use now. Paste the one you saved last."
        }
    }

    private static func of(_ failure: KeySlotError) -> LocalizedStringResource {
        switch failure {
        case .unreadable:
            return "That passkey's slot in your backup folder can't be read. Use your key instead."
        case .laterVersion:
            return "That passkey's slot comes from a newer Envsurance. Update this copy, or use your key."
        case .wrongPasskey:
            return "That passkey doesn't open its slot: the slot was changed. Use your key, then add the passkey again."
        case .notAKey:
            return "That passkey's slot opened, but what it holds isn't a key Envsurance can use."
        case .notSaved(let reason):
            return "The passkey's slot couldn't be saved in your backup folder: \(reason)"
        case .notRemoved(let reason):
            return "The passkey's slot couldn't be removed from your backup folder: \(reason)"
        }
    }

    private static func of(_ failure: RestoreError) -> LocalizedStringResource {
        switch failure {
        case .notCopied(let reason):
            return """
                Envsurance couldn't read the backup: \(reason) If it's in the cloud, check that it's downloaded.
                """
        case .damaged:
            return "This backup opened, but what it holds isn't something Envsurance can read."
        case .notWritten(let path):
            return """
                Envsurance couldn't write \(Home.display(path)). The files listed before it are restored; the \
                rest are not.
                """
        case .noNewFolder(let path):
            return "Envsurance couldn't make a new folder in \(Home.display(path)). Choose another place."
        case .notStashed(let path):
            return """
                Envsurance couldn't stash \(Home.display(path)), so nothing was restored. Stash the files somewhere \
                else, or switch stashing off.
                """
        case .notRemoved(let path):
            return "Envsurance couldn't delete \(Home.display(path)). Delete it in Finder."
        }
    }
}

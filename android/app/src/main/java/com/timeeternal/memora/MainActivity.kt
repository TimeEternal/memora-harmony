package com.timeeternal.memora

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import coil3.ImageLoader
import coil3.SingletonImageLoader
import coil3.network.okhttp.OkHttpNetworkFetcherFactory
import com.timeeternal.memora.services.auth.AuthService
import com.timeeternal.memora.services.network.HttpClient
import com.timeeternal.memora.services.security.SecureVaultService
import com.timeeternal.memora.services.storage.LocalMemoryRepository
import com.timeeternal.memora.theme.MemoraTheme
import com.timeeternal.memora.ui.screens.HomeScreen
import com.timeeternal.memora.ui.screens.IncomingSharePayload
import com.timeeternal.memora.ui.screens.MemoryDetailScreen
import kotlinx.coroutines.flow.MutableStateFlow

class MainActivity : ComponentActivity() {
    private val incomingShareFlow = MutableStateFlow<IncomingSharePayload?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()

        SecureVaultService.init(applicationContext)
        AuthService.instance.restoreSession()
        LocalMemoryRepository.instance.init(applicationContext)

        SingletonImageLoader.setSafe { context ->
            ImageLoader.Builder(context)
                .components {
                    add(OkHttpNetworkFetcherFactory(callFactory = { HttpClient.sharedClient }))
                }
                .build()
        }

        extractShareIntent(intent)?.let { incomingShareFlow.value = it }

        setContent {
            val snapshot by LocalMemoryRepository.instance.state.collectAsState()
            val pendingShare by incomingShareFlow.collectAsState()

            MemoraTheme {
                val navController = rememberNavController()
                NavHost(navController = navController, startDestination = "home") {
                    composable("home") {
                        HomeScreen(
                            snapshot = snapshot,
                            incomingShare = pendingShare,
                            onConsumeShare = { incomingShareFlow.value = null },
                            onOpenDetail = { id, q, peers, pTitle, pBody ->
                                val peerStr = peers.joinToString(",")
                                navController.navigate(
                                    "detail/${enc(id)}?q=${enc(q)}&peers=${enc(peerStr)}&pt=${enc(pTitle)}&pb=${enc(pBody)}"
                                )
                            }
                        )
                    }
                    composable(
                        route = "detail/{memoryId}?q={q}&peers={peers}&pt={pt}&pb={pb}",
                        arguments = listOf(
                            navArgument("memoryId") { type = NavType.StringType },
                            navArgument("q") { type = NavType.StringType; defaultValue = "" },
                            navArgument("peers") { type = NavType.StringType; defaultValue = "" },
                            navArgument("pt") { type = NavType.StringType; defaultValue = "" },
                            navArgument("pb") { type = NavType.StringType; defaultValue = "" }
                        )
                    ) { backStack ->
                        val args = backStack.arguments
                        val peersRaw = dec(args?.getString("peers"))
                        val peers = if (peersRaw.isEmpty()) emptyList() else peersRaw.split(',').filter { it.isNotEmpty() }
                        MemoryDetailScreen(
                            memoryId = dec(args?.getString("memoryId")),
                            recallQuery = dec(args?.getString("q")),
                            recallPeerIds = peers,
                            pushTitle = dec(args?.getString("pt")),
                            pushBody = dec(args?.getString("pb")),
                            snapshot = snapshot,
                            onBack = { navController.popBackStack() },
                            onOpenMemory = { nextId ->
                                navController.navigate("detail/${enc(nextId)}?q=&peers=&pt=&pb=")
                            }
                        )
                    }
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        extractShareIntent(intent)?.let { incomingShareFlow.value = it }
    }

    private fun extractShareIntent(intent: Intent?): IncomingSharePayload? {
        if (intent == null) return null
        return when (intent.action) {
            Intent.ACTION_SEND -> {
                val text = intent.getStringExtra(Intent.EXTRA_TEXT)
                val uri = getParcelableUri(intent, Intent.EXTRA_STREAM)
                if (text.isNullOrBlank() && uri == null) null else IncomingSharePayload(text, uri)
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                val list = getParcelableUriList(intent, Intent.EXTRA_STREAM)
                val first = list?.firstOrNull() ?: return null
                IncomingSharePayload(null, first)
            }
            else -> null
        }
    }

    @Suppress("DEPRECATION")
    private fun getParcelableUri(intent: Intent, key: String): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(key, Uri::class.java)
        } else {
            intent.getParcelableExtra(key)
        }

    @Suppress("DEPRECATION")
    private fun getParcelableUriList(intent: Intent, key: String): ArrayList<Uri>? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(key, Uri::class.java)
        } else {
            intent.getParcelableArrayListExtra(key)
        }

    private fun enc(v: String): String = Uri.encode(v)
    private fun dec(v: String?): String = v?.let { Uri.decode(it) }.orEmpty()
}

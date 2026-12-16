package app.shootingcompanion.logbook

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.view.WindowCompat
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import java.io.File
import java.nio.file.Files
import java.util.UUID
import kotlin.math.min
import kotlin.math.roundToInt

private val petrol = Color.rgb(10, 29, 27)
private val mint = Color.rgb(188, 244, 220)
private val muted = Color.rgb(29, 61, 56)
private const val GUIDE = "guide"
private const val ASKED = "askedCamera"
private val imageName = Regex("[0-9]{4}[.]jpg")

/** Document-only preview. Guides are a separate view and never reach the JPEG. */
class DocumentCamera : ComponentActivity() {
    // Let an in-flight write complete across an Activity recreation. Only the
    // currently visible owner receives the completion, even after rotation.
    class CaptureState : ViewModel() {
        var writing = false
        var returnWhenSaved = false
        var onReady: ((Boolean) -> Unit)? = null

        fun settle(success: Boolean) {
            writing = false
            onReady?.invoke(success)
        }
    }

    private val session by lazy { ViewModelProvider(this)[CaptureState::class.java] }
    private lateinit var directory: File
    private lateinit var preview: PreviewView
    private lateinit var guide: PaperGuide
    private lateinit var countLabel: TextView
    private lateinit var done: TextView
    private lateinit var shutter: View
    private lateinit var tip: TextView
    private val guides = mutableListOf<TextView>()
    private var capture: ImageCapture? = null
    private var asked = false
    private var single = false
    private var number = 0

    private val permission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) startCamera() else {
            notice("Geen cameratoegang. Je kunt nog foto’s kiezen.")
            leave()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val batch = intent.getStringExtra("batch")
        if (batch == null || runCatching { UUID.fromString(batch).toString() }.getOrNull() != batch) {
            finish()
            return
        }
        directory = File(filesDir, "logbook-camera/$batch")
        if (!directory.isDirectory && !directory.mkdirs()) {
            notice("Geen ruimte voor de foto. Controleer de opslag.")
            finish()
            return
        }
        single = intent.getBooleanExtra("single", false)
        buildScreen()
        chooseGuide(savedInstanceState?.getInt(GUIDE) ?: 0)
        session.onReady = ::saved
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() = leave()
        })
        refresh()
        if (!session.writing && ((single && number > 0) || session.returnWhenSaved)) {
            leave()
            return
        }
        asked = savedInstanceState?.getBoolean(ASKED) == true
        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            startCamera()
        } else if (!asked) {
            asked = true
            permission.launch(Manifest.permission.CAMERA)
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        if (::guide.isInitialized) outState.putInt(GUIDE, guide.mode)
        outState.putBoolean(ASKED, asked)
        super.onSaveInstanceState(outState)
    }

    override fun onDestroy() {
        if (::guide.isInitialized) session.onReady = null
        super.onDestroy()
    }

    private fun notice(text: String) = Toast.makeText(this, text, Toast.LENGTH_SHORT).show()

    private fun startCamera() {
        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            if (isFinishing || isDestroyed) return@addListener
            try {
                val provider = future.get()
                val display = Preview.Builder().build()
                display.setSurfaceProvider(preview.surfaceProvider)
                val image = ImageCapture.Builder()
                    .setCaptureMode(ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY)
                    .build()
                provider.bindToLifecycle(this, CameraSelector.DEFAULT_BACK_CAMERA, display, image)
                capture = image
                refresh()
            } catch (_: Exception) {
                notice("De camera is niet beschikbaar. Kies een bestaande foto.")
                leave()
            }
        }, mainExecutor)
    }

    private fun files() = directory.listFiles().orEmpty().filter {
        imageName.matches(it.name) && it.isFile && it.length() > 0
    }

    private fun refresh() {
        number = files().size
        countLabel.text = when {
            session.writing -> "Bewaren…"
            single -> "Foto"
            number == 1 -> "1 foto"
            else -> "$number foto’s"
        }
        done.isEnabled = !session.writing && number > 0
        done.alpha = if (done.isEnabled) 1f else 0.45f
        shutter.isEnabled = capture != null && !session.writing
        shutter.alpha = if (shutter.isEnabled) 1f else 0.45f
    }

    private fun leave() {
        if (session.writing) {
            session.returnWhenSaved = true
            return
        }
        number = files().size
        setResult(
            if (number > 0) RESULT_OK else RESULT_CANCELED,
            Intent().putExtra("batch", directory.name).putExtra("count", number),
        )
        finish()
    }

    private fun saved(success: Boolean) {
        if (!success) notice("Foto niet bewaard. Controleer de opslag en probeer opnieuw.")
        refresh()
        if (session.returnWhenSaved || (success && single)) leave()
    }

    private fun takePhoto() {
        val image = capture ?: return
        if (session.writing || isFinishing) return
        val state = session
        val first = (files().maxOfOrNull { it.nameWithoutExtension.toInt() } ?: 0) + 1
        val pair = runCatching {
            (first..9999).firstNotNullOfOrNull { i ->
                val base = i.toString().padStart(4, '0')
                val part = File(directory, "$base.part")
                val output = File(directory, "$base.jpg")
                if (!output.exists() && part.createNewFile()) part to output else null
            }
        }.getOrNull()
        if (pair == null) {
            notice("Geen ruimte voor een extra foto.")
            return
        }
        val (part, output) = pair
        state.writing = true
        refresh()
        try {
            preview.display?.let { image.targetRotation = it.rotation }
            image.takePicture(
                ImageCapture.OutputFileOptions.Builder(part).build(),
                mainExecutor,
                object : ImageCapture.OnImageSavedCallback {
                    override fun onImageSaved(result: ImageCapture.OutputFileResults) {
                        // CameraX has closed the completed file. Files.move without
                        // REPLACE_EXISTING protects every earlier numbered original.
                        val success = runCatching {
                            check(part.length() > 0)
                            Files.move(part.toPath(), output.toPath())
                        }.isSuccess
                        if (!success) part.delete()
                        state.settle(success)
                    }

                    override fun onError(error: ImageCaptureException) {
                        part.delete()
                        state.settle(false)
                    }
                },
            )
        } catch (_: Exception) {
            part.delete()
            state.settle(false)
        }
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).roundToInt()

    private fun pill(color: Int, radius: Int = 16) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
    }

    private fun label(text: String, size: Float = 15f, click: (() -> Unit)? = null) =
        TextView(this).apply {
            this.text = text
            setTextColor(Color.WHITE)
            textSize = size
            gravity = Gravity.CENTER
            setPadding(dp(4), dp(4), dp(4), dp(4))
            if (click != null) {
                isFocusable = true
                minimumHeight = dp(48)
                setTypeface(typeface, Typeface.BOLD)
                setOnClickListener { click() }
            }
        }

    private fun row() = LinearLayout(this).apply {
        gravity = Gravity.CENTER
        orientation = LinearLayout.HORIZONTAL
    }

    private fun equal() = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)

    private fun chooseGuide(index: Int) {
        guide.mode = index
        guide.invalidate()
        guides.forEachIndexed { i, option ->
            option.isSelected = i == index
            option.background = pill(if (i == index) mint else muted)
            option.setTextColor(if (i == index) petrol else Color.WHITE)
        }
        tip.text = when (index) {
            0 -> "Laat wat ruimte rond het papier."
            1 -> "Houd een volledige ring in beeld."
            else -> "Houd je telefoon evenwijdig aan het papier."
        }
    }

    private fun buildScreen() {
        val wide = resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val root = LinearLayout(this).apply {
            orientation = if (wide) LinearLayout.HORIZONTAL else LinearLayout.VERTICAL
            setBackgroundColor(petrol)
            setOnApplyWindowInsetsListener { view, insets ->
                val safe = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                view.setPadding(safe.left, safe.top, safe.right, safe.bottom)
                insets
            }
        }
        WindowCompat.setDecorFitsSystemWindows(window, false)
        val header = row()
        header.setPadding(dp(8), dp(6), dp(8), dp(6))
        header.addView(label("Terug") { leave() }, equal())
        countLabel = label("", 16f).apply {
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
            setTypeface(typeface, Typeface.BOLD)
        }
        header.addView(countLabel, equal())
        done = label("Klaar") { leave() }.apply {
            setTextColor(petrol)
            background = pill(mint)
            if (single) visibility = View.INVISIBLE
        }
        header.addView(done, equal())
        if (!wide) root.addView(header, MATCH_PARENT, WRAP_CONTENT)
        preview = PreviewView(this).apply {
            scaleType = PreviewView.ScaleType.FILL_CENTER
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        }
        guide = PaperGuide(this)
        val frame = FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            addView(preview, MATCH_PARENT, MATCH_PARENT)
            addView(guide, MATCH_PARENT, MATCH_PARENT)
        }
        root.addView(frame, if (wide) LinearLayout.LayoutParams(0, MATCH_PARENT, 1f)
            else LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
        val strip = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(8), 0, dp(8), dp(10))
        }
        if (wide) strip.addView(header, MATCH_PARENT, WRAP_CONTENT)
        tip = label("", 14f).apply { setTextColor(mint) }
        strip.addView(tip, MATCH_PARENT, WRAP_CONTENT)
        val modes = row().apply { background = pill(muted) }
        for ((i, title) in listOf("Kaart", "Deel", "Uit").withIndex()) {
            val item = label(title) { chooseGuide(i) }
            item.contentDescription = listOf("Kader voor hele kaart", "Kader voor deelfoto", "Kader uit")[i]
            guides.add(item)
            modes.addView(item, equal())
        }
        strip.addView(modes, MATCH_PARENT, WRAP_CONTENT)
        shutter = View(this).apply {
            contentDescription = "Foto maken"
            isFocusable = true
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.WHITE)
                setStroke(dp(6), mint)
            }
            setOnClickListener { takePhoto() }
        }
        strip.addView(shutter, LinearLayout.LayoutParams(dp(72), dp(72)).apply { topMargin = dp(10) })
        val controls = ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
            addView(strip, MATCH_PARENT, WRAP_CONTENT)
        }
        root.addView(controls, if (wide) min(dp(276), resources.displayMetrics.widthPixels / 2)
            else MATCH_PARENT, if (wide) MATCH_PARENT else WRAP_CONTENT)
        setContentView(root)
    }
}

private class PaperGuide(context: Context) : View(context) {
    var mode = 0
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    private val path = Path()
    override fun onDraw(canvas: Canvas) {
        if (mode == 2) return
        val d = resources.displayMetrics.density
        val frameWidth = width * if (mode == 0) 0.84f else 0.62f
        val frameHeight = height * if (mode == 0) 0.84f else 0.62f
        val x = width / 2f
        val y = height / 2f
        val a = min(frameWidth, frameHeight * (if (mode == 0) 1.4f else 1f)) / 2
        val b = min(frameHeight, frameWidth * (if (mode == 0) 1.4f else 1f)) / 2
        val leg = min(28f * d, min(a, b) * 0.32f)
        path.rewind()
        for (sx in intArrayOf(-1, 1)) for (sy in intArrayOf(-1, 1)) {
            val u = x + sx * a
            val v = y + sy * b
            path.moveTo(u - sx * leg, v)
            path.lineTo(u, v)
            path.lineTo(u, v - sy * leg)
        }
        stroke.color = Color.argb(150, 0, 25, 22)
        stroke.strokeWidth = 6f * d
        canvas.drawPath(path, stroke)
        stroke.color = mint
        stroke.strokeWidth = 3f * d
        canvas.drawPath(path, stroke)
    }
}
